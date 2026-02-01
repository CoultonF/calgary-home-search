defmodule CalgaryHomeSearch.Scrapers.HouseSigma do
  @moduledoc """
  Scraper adapter for HouseSigma listings.

  Uses Req for HTTP requests to interact with HouseSigma's web API.
  Requires authentication via email/password to access listing data.

  ## Configuration

  Set the following environment variables (or configure in `config/runtime.exs`):

    - `HOUSE_SIGMA_EMAIL` — HouseSigma account email
    - `HOUSE_SIGMA_PASSWORD` — HouseSigma account password

  ## Discovered Endpoints

  - Login: `POST https://housesigma.com/bkv2/api/member/login`
    - Body: JSON `{"email": "...", "password": "...", "app_id": "web"}`
    - Returns JSON with session token in `data.token` and sets session cookies
  - Listings: `POST https://housesigma.com/bkv2/api/soldlisting/list`
    - Body: JSON with `community_id_list`, `house_type`, `price_min`/`price_max`, etc.
    - Returns JSON with `data.list` array of listing objects and `data.total_count`

  ## Session Management

  The adapter authenticates once per scrape run via `login/1`, which returns
  a session map containing cookies and token. This session is passed to
  subsequent API requests to maintain authentication state.
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  @login_url "https://housesigma.com/bkv2/api/member/login"
  @listings_url "https://housesigma.com/bkv2/api/soldlisting/list"
  @user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

  # Calgary bounding box for HouseSigma
  @calgary_lat_min 50.84
  @calgary_lat_max 51.21
  @calgary_lng_min -114.32
  @calgary_lng_max -113.86

  @records_per_page 50
  @rate_limit_ms 2_000

  @doc """
  Authenticates with HouseSigma and returns a session map.

  Reads credentials from application config (sourced from env vars).

  Returns:
    - `{:ok, session}` — session map with `:cookies` and `:token` keys
    - `{:error, :no_credentials}` — if email or password is not configured
    - `{:error, reason}` — if login request fails
  """
  @spec login(keyword()) :: {:ok, map()} | {:error, term()}
  def login(opts \\ []) do
    config = Keyword.get(opts, :config, default_config())
    email = Keyword.get(config, :email)
    password = Keyword.get(config, :password)

    cond do
      is_nil(email) or email == "" ->
        Logger.warning("HouseSigma: HOUSE_SIGMA_EMAIL is not configured, skipping login")
        {:error, :no_credentials}

      is_nil(password) or password == "" ->
        Logger.warning("HouseSigma: HOUSE_SIGMA_PASSWORD is not configured, skipping login")
        {:error, :no_credentials}

      true ->
        do_login(email, password, opts)
    end
  end

  defp do_login(email, password, opts) do
    req_options = Keyword.get(opts, :req_options, [])

    body = %{
      "email" => email,
      "password" => password,
      "app_id" => "web"
    }

    req_opts =
      Keyword.merge(
        [
          json: body,
          headers: [
            {"user-agent", @user_agent},
            {"content-type", "application/json"},
            {"origin", "https://housesigma.com"},
            {"referer", "https://housesigma.com/"}
          ],
          receive_timeout: 15_000,
          redirect: false
        ],
        req_options
      )

    case Req.post(@login_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: body, headers: headers}} ->
        parse_login_response(body, headers)

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.error("HouseSigma: Login failed with status #{status}: #{inspect(body)}")
        {:error, {:login_failed, status}}

      {:error, reason} ->
        Logger.error("HouseSigma: Login request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp parse_login_response(%{"data" => data} = body, headers) when is_map(data) do
    error_code = Map.get(body, "err_code", 0)

    if error_code == 0 do
      token = Map.get(data, "token")
      cookies = extract_cookies(headers)

      session = %{
        token: token,
        cookies: cookies
      }

      Logger.info("HouseSigma: Login successful")
      {:ok, session}
    else
      error_msg = Map.get(body, "err_msg", "Unknown error")
      Logger.error("HouseSigma: Login returned error: #{error_msg} (code: #{error_code})")
      {:error, {:login_error, error_msg}}
    end
  end

  defp parse_login_response(body, _headers) do
    Logger.error("HouseSigma: Unexpected login response format: #{inspect(body)}")
    {:error, :unexpected_response}
  end

  defp extract_cookies(headers) do
    headers
    |> Enum.filter(fn {name, _value} -> String.downcase(name) == "set-cookie" end)
    |> Enum.flat_map(fn {_name, values} ->
      values
      |> List.wrap()
      |> Enum.map(fn cookie_str ->
        cookie_str
        |> String.split(";")
        |> List.first("")
        |> String.trim()
      end)
    end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("; ")
  end

  @doc """
  Builds Req options that apply session authentication to a request.

  Adds the session cookie header and authorization token if present.
  """
  @spec session_headers(map()) :: [{String.t(), String.t()}]
  def session_headers(%{token: token, cookies: cookies}) do
    headers = [
      {"user-agent", @user_agent},
      {"origin", "https://housesigma.com"},
      {"referer", "https://housesigma.com/"}
    ]

    headers =
      if cookies != "" do
        [{"cookie", cookies} | headers]
      else
        headers
      end

    if token do
      [{"authorization", "Bearer #{token}"} | headers]
    else
      headers
    end
  end

  def session_headers(_), do: [{"user-agent", @user_agent}]

  @impl true
  def fetch_listings(opts \\ []) do
    Logger.info("HouseSigma: Starting fetch_listings")
    req_options = Keyword.get(opts, :req_options, [])
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)

    with {:ok, session} <- login(opts) do
      fetch_all_pages(session, req_options, rate_limit_ms)
    end
  end

  @impl true
  def parse_listing(raw) do
    address = build_address(raw)
    price = parse_price(Map.get(raw, "sold_price") || Map.get(raw, "list_price"))
    bedrooms = parse_integer(Map.get(raw, "bedroom"))
    bathrooms = parse_float(Map.get(raw, "bathroom"))
    sqft = parse_sqft(Map.get(raw, "house_area"))
    lat = parse_float(Map.get(raw, "lat"))
    lng = parse_float(Map.get(raw, "lng"))
    listing_url = build_listing_url(raw)

    {:ok,
     %{
       address: address,
       price: price,
       bedrooms: bedrooms,
       bathrooms: bathrooms,
       sqft: sqft,
       listing_url: listing_url,
       listing_source: "house_sigma",
       status: "active",
       lat: lat,
       lng: lng
     }}
  end

  # --- Private: listing fetch helpers ---

  defp fetch_all_pages(session, req_options, rate_limit_ms) do
    case fetch_page(session, 1, req_options) do
      {:ok, listings, total_count} ->
        total_pages = ceil(total_count / @records_per_page)
        Logger.info("HouseSigma: Page 1/#{total_pages} fetched, #{length(listings)} results")

        remaining =
          fetch_remaining_pages(session, 2, total_pages, req_options, rate_limit_ms)

        {:ok, listings ++ remaining}

      {:error, _reason} = error ->
        error
    end
  end

  defp fetch_remaining_pages(_session, start_page, total_pages, _req_options, _rate_limit_ms)
       when start_page > total_pages do
    []
  end

  defp fetch_remaining_pages(session, start_page, total_pages, req_options, rate_limit_ms) do
    Enum.reduce(start_page..total_pages, [], fn page, acc ->
      Process.sleep(rate_limit_ms)

      case fetch_page(session, page, req_options) do
        {:ok, listings, _total_count} ->
          Logger.info(
            "HouseSigma: Page #{page}/#{total_pages} fetched, #{length(listings)} results"
          )

          acc ++ listings

        {:error, reason} ->
          Logger.error("HouseSigma: Failed to fetch page #{page}: #{inspect(reason)}")
          acc
      end
    end)
  end

  defp fetch_page(session, page, req_options) do
    body = build_search_params(page)
    headers = session_headers(session)

    req_opts =
      Keyword.merge(
        [
          json: body,
          headers: headers,
          receive_timeout: 30_000
        ],
        req_options
      )

    case Req.post(@listings_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: %{"data" => data}}} when is_map(data) ->
        listings = Map.get(data, "list", [])
        total_count = Map.get(data, "total_count", length(listings))
        {:ok, listings, total_count}

      {:ok, %Req.Response{status: 200, body: %{"err_code" => err_code, "err_msg" => err_msg}}}
      when err_code != 0 ->
        Logger.error("HouseSigma: API error #{err_code}: #{err_msg}")
        {:error, {:api_error, err_code, err_msg}}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.error("HouseSigma: Unexpected status #{status}: #{inspect(body)}")
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        Logger.error("HouseSigma: Request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp build_search_params(page) do
    %{
      "community_id_list" => [],
      "house_type" => [],
      "price_min" => 0,
      "price_max" => 0,
      "area" => %{
        "lat_min" => @calgary_lat_min,
        "lat_max" => @calgary_lat_max,
        "lng_min" => @calgary_lng_min,
        "lng_max" => @calgary_lng_max
      },
      "page_num" => page,
      "page_size" => @records_per_page,
      "province_id" => "AB",
      "city_id" => "Calgary",
      "type" => "list",
      "app_id" => "web"
    }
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
