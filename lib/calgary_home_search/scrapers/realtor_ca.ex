defmodule CalgaryHomeSearch.Scrapers.RealtorCa do
  @moduledoc """
  Scraper adapter for Realtor.ca listings.

  Uses the Realtor.ca internal JSON API via Req to fetch
  Calgary-area listings. The API endpoint is an unauthenticated POST
  at `https://api2.realtor.ca/Listing.svc/PropertySearch_Post`
  with form-encoded parameters.
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  @api_url "https://api2.realtor.ca/Listing.svc/PropertySearch_Post"

  # Calgary bounding box coordinates
  @latitude_min "50.84"
  @latitude_max "51.21"
  @longitude_min "-114.32"
  @longitude_max "-113.86"

  @records_per_page 50
  @rate_limit_ms 2_000

  @user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

  @default_runner CalgaryHomeSearch.Scrapers.PlaywrightRunner

  @impl true
  def fetch_listings(opts \\ []) do
    Logger.info("RealtorCa: Starting fetch_listings with opts: #{inspect(opts)}")
    # :runner option for future Playwright-based scraping (US-008+)
    _runner = Keyword.get(opts, :runner, @default_runner)
    records_per_page = Keyword.get(opts, :records_per_page, @records_per_page)
    req_options = Keyword.get(opts, :req_options, default_req_options())
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)

    case fetch_page(1, records_per_page, req_options) do
      {:ok, %{"Results" => results, "Paging" => paging}} ->
        total_pages = Map.get(paging, "TotalPages", 1)
        Logger.info("RealtorCa: Page 1/#{total_pages} fetched, #{length(results)} results")

        remaining_results =
          fetch_remaining_pages(2, total_pages, records_per_page, req_options, rate_limit_ms)

        {:ok, results ++ remaining_results}

      {:ok, %{"Results" => results}} ->
        {:ok, results}

      {:error, reason} = error ->
        Logger.error("RealtorCa: Failed to fetch page 1: #{inspect(reason)}")
        error
    end
  end

  defp default_req_options do
    Application.get_env(:calgary_home_search, __MODULE__, [])
  end

  @impl true
  def parse_listing(raw) do
    property = Map.get(raw, "Property", %{})
    building = Map.get(raw, "Building", %{})
    address_data = get_in(property, ["Address"]) || %{}

    address = Map.get(address_data, "AddressText") || build_address(property)
    price = parse_price(Map.get(property, "Price"))
    bedrooms = parse_integer(Map.get(building, "Bedrooms"))
    bathrooms = parse_float(Map.get(building, "BathroomTotal"))
    sqft = parse_sqft(Map.get(building, "SizeInterior"))
    lat = parse_float(Map.get(address_data, "Latitude"))
    lng = parse_float(Map.get(address_data, "Longitude"))
    listing_url = build_listing_url(raw)

    mls_id = Map.get(raw, "MlsNumber")

    {:ok,
     %{
       address: address,
       price: price,
       bedrooms: bedrooms,
       bathrooms: bathrooms,
       sqft: sqft,
       listing_url: listing_url,
       listing_source: "realtor_ca",
       status: "active",
       lat: lat,
       lng: lng,
       mls_id: mls_id
     }}
  end

  defp build_address(property) do
    address_data = Map.get(property, "Address", %{})

    [
      Map.get(address_data, "StreetAddress"),
      Map.get(address_data, "City"),
      Map.get(address_data, "Province")
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
    |> case do
      "" -> nil
      addr -> addr
    end
  end

  defp build_listing_url(raw) do
    cond do
      url = Map.get(raw, "RelativeURLEn") ->
        "https://www.realtor.ca" <> url

      id = Map.get(raw, "Id") ->
        "https://www.realtor.ca/real-estate/#{id}"

      mls = Map.get(raw, "MlsNumber") ->
        "https://www.realtor.ca/real-estate/#{mls}"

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
  defp parse_sqft(_), do: nil

  defp fetch_remaining_pages(
         start_page,
         total_pages,
         _records_per_page,
         _req_options,
         _rate_limit_ms
       )
       when start_page > total_pages do
    []
  end

  defp fetch_remaining_pages(
         start_page,
         total_pages,
         records_per_page,
         req_options,
         rate_limit_ms
       ) do
    Enum.reduce(start_page..total_pages, [], fn page, acc ->
      Process.sleep(rate_limit_ms)

      case fetch_page(page, records_per_page, req_options) do
        {:ok, %{"Results" => results}} ->
          Logger.info(
            "RealtorCa: Page #{page}/#{total_pages} fetched, #{length(results)} results"
          )

          acc ++ results

        {:error, reason} ->
          Logger.error("RealtorCa: Failed to fetch page #{page}: #{inspect(reason)}")
          acc
      end
    end)
  end

  defp fetch_page(page, records_per_page, req_options) do
    params = build_params(page, records_per_page)

    if Keyword.has_key?(req_options, :plug) do
      fetch_page_req(params, req_options)
    else
      fetch_page_curl(params)
    end
  end

  # Used in tests via Req.Test stubs
  defp fetch_page_req(params, req_options) do
    req_opts =
      Keyword.merge(
        [
          form: params,
          headers: request_headers(),
          receive_timeout: 30_000
        ],
        req_options
      )

    case Req.post(@api_url, req_opts) do
      {:ok, %Req.Response{status: 200, body: body}} when is_map(body) ->
        {:ok, body}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Production path: uses system curl to bypass Imperva TLS fingerprinting
  defp fetch_page_curl(params) do
    form_body = Enum.map_join(params, "&", fn {k, v} -> "#{URI.encode(k)}=#{URI.encode(v)}" end)

    headers =
      request_headers()
      |> Enum.flat_map(fn {k, v} -> ["-H", "#{k}: #{v}"] end)

    args =
      [
        "-s",
        "-X",
        "POST",
        "-w",
        "\n%{http_code}",
        "--max-time",
        "30",
        "-H",
        "content-type: application/x-www-form-urlencoded",
        "--compressed"
      ] ++
        headers ++
        [
          "-d",
          form_body,
          @api_url
        ]

    case System.cmd("curl", args, stderr_to_stdout: true) do
      {output, 0} ->
        parse_curl_response(output)

      {output, exit_code} ->
        Logger.error("RealtorCa: curl exited with code #{exit_code}: #{output}")
        {:error, {:curl_failed, exit_code}}
    end
  end

  defp parse_curl_response(output) do
    lines = String.split(output, "\n")
    status_line = List.last(lines) |> String.trim()
    body_text = lines |> Enum.drop(-1) |> Enum.join("\n")

    case Integer.parse(status_line) do
      {200, _} ->
        case Jason.decode(body_text) do
          {:ok, body} when is_map(body) -> {:ok, body}
          {:ok, _} -> {:error, :unexpected_response_format}
          {:error, reason} -> {:error, {:json_decode_error, reason}}
        end

      {status, _} ->
        {:error, {:unexpected_status, status}}

      :error ->
        {:error, {:curl_parse_error, output}}
    end
  end

  defp request_headers do
    [
      {"user-agent", @user_agent},
      {"origin", "https://www.realtor.ca"},
      {"referer", "https://www.realtor.ca/"},
      {"accept", "*/*"},
      {"accept-language", "en-US,en;q=0.9"}
    ]
  end

  defp build_params(page, records_per_page) do
    [
      {"CultureId", "1"},
      {"ApplicationId", "37"},
      {"PropertySearchTypeId", "1"},
      {"TransactionTypeId", "2"},
      {"LatitudeMin", @latitude_min},
      {"LatitudeMax", @latitude_max},
      {"LongitudeMin", @longitude_min},
      {"LongitudeMax", @longitude_max},
      {"RecordsPerPage", to_string(records_per_page)},
      {"CurrentPage", to_string(page)}
    ]
  end
end
