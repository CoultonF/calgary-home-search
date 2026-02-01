defmodule CalgaryHomeSearch.Scrapers.HouseSigma do
  @moduledoc """
  Scraper adapter for HouseSigma listings.

  Uses Req for HTTP requests to interact with HouseSigma's web API (v5).
  Requires authentication via email/password to access listing data.

  ## Configuration

  Set the following environment variables (or configure in `config/runtime.exs`):

    - `HOUSE_SIGMA_EMAIL` — HouseSigma account email
    - `HOUSE_SIGMA_PASSWORD` — HouseSigma account password

  ## API Flow

  1. `POST /init/accesstoken/new` — obtain anonymous access token
  2. `POST /init/app` — initialize session with province
  3. `POST /auth/user/signin` — authenticate with credentials + access token
  4. `POST /search/mapsearchv3/listing` — fetch map listing pins by area

  ## Session Management

  The adapter obtains an access token, optionally signs in with credentials,
  then uses the token for subsequent listing API requests.
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  @api_base "https://housesigma.com/bkv2/api"
  @access_token_url "#{@api_base}/init/accesstoken/new"
  @init_app_url "#{@api_base}/init/app"
  @signin_url "#{@api_base}/auth/user/signin"
  @listing_url "#{@api_base}/search/mapsearchv3/listing"
  @user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

  # Calgary bounding box for HouseSigma
  @calgary_lat_min 50.84
  @calgary_lat_max 51.21
  @calgary_lng_min -114.32
  @calgary_lng_max -113.86

  @api_salt "ZckdTeV3kGyZd80q"
  @rate_limit_ms 2_000

  @doc """
  Obtains an access token and optionally signs in with credentials.

  The access token is always obtained first (anonymous). If email/password
  are configured, a signin is attempted to get a full session.

  Returns:
    - `{:ok, session}` — session map with `:access_token` key
    - `{:error, reason}` — if access token or login fails
  """
  @spec login(keyword()) :: {:ok, map()} | {:error, term()}
  def login(opts \\ []) do
    req_options = Keyword.get(opts, :req_options, [])

    with {:ok, access_token} <- get_access_token(req_options) do
      # Initialize the app session with AB province
      init_app(access_token, req_options)

      config = Keyword.get(opts, :config, default_config())
      email = Keyword.get(config, :email)
      password = Keyword.get(config, :password)

      if valid_credential?(email) and valid_credential?(password) do
        case do_signin(email, password, access_token, req_options) do
          {:ok, session} ->
            {:ok, session}

          {:error, reason} ->
            Logger.warning(
              "HouseSigma: Signin failed (#{inspect(reason)}), continuing with access token only"
            )

            {:ok, %{access_token: access_token}}
        end
      else
        Logger.info("HouseSigma: No credentials configured, using access token only")
        {:ok, %{access_token: access_token}}
      end
    end
  end

  defp valid_credential?(val), do: is_binary(val) and val != ""

  defp get_access_token(req_options) do
    req_opts =
      Keyword.merge(
        [
          json: %{},
          headers: base_headers(),
          receive_timeout: 15_000
        ],
        req_options
      )

    case Req.post(@access_token_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: %{"status" => true, "data" => data}}} ->
        token = Map.get(data, "access_token")

        if token do
          Logger.info("HouseSigma: Access token obtained")
          {:ok, token}
        else
          Logger.error("HouseSigma: Access token response missing token")
          {:error, :no_access_token}
        end

      {:ok, %Req.Response{status: 200, body: body}} ->
        error = get_in(body, ["error", "message"]) || "unknown"
        Logger.error("HouseSigma: Access token failed: #{error}")
        {:error, {:access_token_failed, error}}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        Logger.error("HouseSigma: Access token request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp init_app(access_token, req_options) do
    req_opts =
      Keyword.merge(
        [
          json: %{"lang" => "en_US", "province" => "AB"},
          headers: auth_headers(access_token),
          receive_timeout: 15_000
        ],
        req_options
      )

    case Req.post(@init_app_url, req_opts) do
      {:ok, %Req.Response{status: 200}} ->
        :ok

      _ ->
        Logger.warning("HouseSigma: init/app call failed, continuing anyway")
        :ok
    end
  end

  defp do_signin(email, password, access_token, req_options) do
    body = %{
      "email" => email,
      "pass" => password,
      "login_type" => "normal",
      "token" => access_token
    }

    req_opts =
      Keyword.merge(
        [
          json: body,
          headers: auth_headers(access_token),
          receive_timeout: 15_000,
          redirect: false
        ],
        req_options
      )

    case Req.post(@signin_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: %{"status" => true, "data" => data}}}
      when is_map(data) ->
        Logger.info("HouseSigma: Signin successful")
        {:ok, %{access_token: access_token, user: data}}

      {:ok, %Req.Response{status: 200, body: body}} ->
        error_msg = get_in(body, ["error", "message"]) || "unknown"
        Logger.error("HouseSigma: Signin error: #{error_msg}")
        {:error, {:signin_error, error_msg}}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.error("HouseSigma: Signin failed with status #{status}: #{inspect(body)}")
        {:error, {:signin_failed, status}}

      {:error, reason} ->
        Logger.error("HouseSigma: Signin request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  @doc """
  Builds request headers with Bearer authentication.
  """
  @spec session_headers(map()) :: [{String.t(), String.t()}]
  def session_headers(%{access_token: token}) when is_binary(token) do
    auth_headers(token)
  end

  def session_headers(_), do: base_headers()

  @default_runner CalgaryHomeSearch.Scrapers.PlaywrightRunner

  @impl true
  def fetch_listings(opts \\ []) do
    Logger.info("HouseSigma: Starting fetch_listings")
    # :runner option for future Playwright-based scraping (US-011+)
    _runner = Keyword.get(opts, :runner, @default_runner)
    req_options = Keyword.get(opts, :req_options, [])
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)

    with {:ok, session} <- login(opts) do
      fetch_listing_pins(session, req_options, rate_limit_ms)
    end
  end

  @impl true
  def parse_listing(raw) do
    address = build_address(raw)
    status = Map.get(raw, "_status", "active")

    price =
      if status == "sold" do
        parse_price(Map.get(raw, "sold_price") || Map.get(raw, "list_price"))
      else
        parse_price(Map.get(raw, "list_price") || Map.get(raw, "sold_price"))
      end

    bedrooms = parse_integer(Map.get(raw, "bedroom"))
    bathrooms = parse_float(Map.get(raw, "bathroom"))
    sqft = parse_sqft(Map.get(raw, "house_area"))
    lat = parse_float(Map.get(raw, "lat"))
    lng = parse_float(Map.get(raw, "lng"))
    listing_url = build_listing_url(raw)

    mls_id = Map.get(raw, "mls")

    {:ok,
     %{
       address: address,
       price: price,
       bedrooms: bedrooms,
       bathrooms: bathrooms,
       sqft: sqft,
       listing_url: listing_url,
       listing_source: "house_sigma",
       status: status,
       lat: lat,
       lng: lng,
       mls_id: mls_id
     }}
  end

  # --- Private: headers ---

  defp base_headers do
    [
      {"user-agent", @user_agent},
      {"origin", "https://housesigma.com"},
      {"referer", "https://housesigma.com/"},
      {"HS-Client-Type", "desktop_v7"},
      {"HS-Client-Version", "7.21.152"}
    ]
  end

  defp auth_headers(access_token) do
    [
      {"authorization", "Bearer #{access_token}"},
      {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"},
      {"HS-Client-Latitude", "51.0447"},
      {"HS-Client-Longitude", "-114.0719"}
      | base_headers()
    ]
  end

  # --- Private: listing fetch helpers ---

  defp fetch_listing_pins(session, req_options, rate_limit_ms) do
    headers = session_headers(session)
    search_body = build_search_params()

    req_opts =
      Keyword.merge(
        [
          json: search_body,
          headers: headers,
          receive_timeout: 30_000
        ],
        req_options
      )

    case Req.post(@listing_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: %{"status" => true, "data" => data}}}
      when is_map(data) ->
        clusters = Map.get(data, "list", [])

        # Build a map of id => {lat, lng} from cluster locations so stubs
        # inherit approximate coordinates when the detail endpoint fails.
        id_coords =
          clusters
          |> Enum.flat_map(fn cluster ->
            location = Map.get(cluster, "location", %{})
            lat = Map.get(location, "lat")
            lng = Map.get(location, "lon")

            cluster
            |> Map.get("ids", [])
            |> Enum.map(fn id -> {id, {lat, lng}} end)
          end)
          |> Map.new()

        all_ids = Map.keys(id_coords)
        total_count = Enum.sum(Enum.map(clusters, & &1["count"]))

        Logger.info(
          "HouseSigma: Got #{length(clusters)} clusters with #{total_count} total listings, #{length(all_ids)} IDs"
        )

        if length(all_ids) > 0 do
          # Fetch detailed listing data for each ID
          fetch_listing_details(all_ids, id_coords, session, req_options, rate_limit_ms)
        else
          alert = Map.get(data, "alert_message", "")

          if alert != "" do
            Logger.warning("HouseSigma: #{alert}")
          end

          {:ok, []}
        end

      {:ok, %Req.Response{status: 200, body: body}} ->
        error = get_in(body, ["error"]) || %{}
        code = Map.get(error, "code", 0)
        msg = Map.get(error, "message", "unknown")
        Logger.error("HouseSigma: Listing search error #{code}: #{msg}")
        {:error, {:api_error, code, msg}}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.error("HouseSigma: Unexpected status #{status}: #{inspect(body)}")
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        Logger.error("HouseSigma: Request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp fetch_listing_details(ids, id_coords, _session, _req_options, _rate_limit_ms) do
    # The detail_v2 endpoint requires AES-CTR + RSA-OAEP encrypted requests.
    # For now, return stubs with approximate coordinates from the cluster
    # location. Each stub has enough data to place a marker on the map and
    # link to the full listing on HouseSigma.
    listings =
      ids
      |> Enum.map(fn id ->
        {lat, lng} = Map.get(id_coords, id, {nil, nil})

        %{
          "id_listing" => id,
          "_status" => "active",
          "lat" => lat,
          "lng" => lng
        }
      end)

    Logger.info("HouseSigma: Created #{length(listings)} listing stubs from map pins")
    {:ok, listings}
  end

  defp build_search_params do
    params = %{
      "community_id_list" => [],
      "house_type" => ["all"],
      "lat1" => @calgary_lat_max,
      "lon1" => @calgary_lng_max,
      "lat2" => @calgary_lat_min,
      "lon2" => @calgary_lng_min,
      "zoom" => 11,
      "list_type" => [1],
      "listing_days" => 0,
      "sold_days" => 90,
      "lang" => "en_US",
      "province" => "AB"
    }

    sign_request(params)
  end

  defp sign_request(params) do
    ts = DateTime.utc_now() |> DateTime.to_unix() |> to_string() |> String.slice(0, 10)

    signature =
      params
      |> Enum.filter(fn {_k, v} -> is_binary(v) or is_number(v) end)
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> Enum.reverse()
      |> Enum.map(fn {k, v} ->
        "#{URI.encode_www_form(k)}=#{URI.encode_www_form(to_string(v))}"
      end)
      |> Enum.join("&")
      |> String.downcase()
      |> Kernel.<>(ts)
      |> Kernel.<>(@api_salt)
      |> then(&:crypto.hash(:md5, &1))
      |> Base.encode16(case: :lower)

    Map.merge(params, %{"signature" => signature, "ts" => ts})
  end

  # --- Private: parse_listing helpers ---

  defp build_address(raw) do
    addr = Map.get(raw, "address")
    city = Map.get(raw, "city")
    province = Map.get(raw, "province")

    [addr, city, province]
    |> Enum.reject(&(is_nil(&1) or &1 == ""))
    |> Enum.join(", ")
    |> case do
      "" -> Map.get(raw, "address_full")
      address -> address
    end
  end

  defp build_listing_url(raw) do
    cond do
      id_listing = Map.get(raw, "id_listing") ->
        "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=#{id_listing}"

      mls = Map.get(raw, "mls") ->
        "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=#{mls}"

      true ->
        nil
    end
  end

  defp parse_price(nil), do: nil

  defp parse_price(price) when is_binary(price) do
    case price |> String.replace(~r/[^0-9]/, "") |> Integer.parse() do
      {value, _} -> value
      :error -> nil
    end
  end

  defp parse_price(price) when is_integer(price), do: price
  defp parse_price(price) when is_float(price), do: round(price)
  defp parse_price(_), do: nil

  defp parse_integer(nil), do: nil

  defp parse_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, _} -> int
      :error -> nil
    end
  end

  defp parse_integer(value) when is_integer(value), do: value
  defp parse_integer(_), do: nil

  defp parse_float(nil), do: nil

  defp parse_float(value) when is_binary(value) do
    case Float.parse(value) do
      {float, _} -> float
      :error -> nil
    end
  end

  defp parse_float(value) when is_float(value), do: value
  defp parse_float(value) when is_integer(value), do: value * 1.0
  defp parse_float(_), do: nil

  defp parse_sqft(nil), do: nil

  defp parse_sqft(value) when is_binary(value) do
    value
    |> String.replace(~r/[^0-9.]/, "")
    |> case do
      "" -> nil
      cleaned -> parse_integer(cleaned)
    end
  end

  defp parse_sqft(value) when is_integer(value), do: value
  defp parse_sqft(value) when is_float(value), do: round(value)
  defp parse_sqft(_), do: nil

  defp default_config do
    Application.get_env(:calgary_home_search, __MODULE__, [])
  end
end
