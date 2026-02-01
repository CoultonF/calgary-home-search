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
  - Listings: Implemented in US-006 (see fetch_listings/1)

  ## Session Management

  The adapter authenticates once per scrape run via `login/1`, which returns
  a session map containing cookies and token. This session is passed to
  subsequent API requests to maintain authentication state.
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  @login_url "https://housesigma.com/bkv2/api/member/login"
  @user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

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
    # TODO: Implement HouseSigma listing fetch in US-006
    # Will use login/1 to get session, then fetch listings with authenticated requests
    Logger.info("HouseSigma.fetch_listings called with opts: #{inspect(Keyword.keys(opts))}")
    {:ok, []}
  end

  @impl true
  def parse_listing(raw) do
    # TODO: Parse HouseSigma listing data in US-006
    Logger.info("HouseSigma.parse_listing called with: #{inspect(Map.keys(raw))}")

    {:ok,
     %{
       address: Map.get(raw, "address"),
       price: Map.get(raw, "price"),
       bedrooms: Map.get(raw, "bedrooms"),
       bathrooms: Map.get(raw, "bathrooms"),
       sqft: Map.get(raw, "sqft"),
       listing_url: Map.get(raw, "url"),
       listing_source: "house_sigma",
       status: "active",
       lat: Map.get(raw, "lat"),
       lng: Map.get(raw, "lng")
     }}
  end

  defp default_config do
    Application.get_env(:calgary_home_search, __MODULE__, [])
  end
end
