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

  @impl true
  def fetch_listings(opts \\ []) do
    Logger.info("RealtorCa: Starting fetch_listings with opts: #{inspect(opts)}")
    records_per_page = Keyword.get(opts, :records_per_page, @records_per_page)

    case fetch_page(1, records_per_page) do
      {:ok, %{"Results" => results, "Paging" => paging}} ->
        total_pages = Map.get(paging, "TotalPages", 1)
        Logger.info("RealtorCa: Page 1/#{total_pages} fetched, #{length(results)} results")

        remaining_results = fetch_remaining_pages(2, total_pages, records_per_page)
        {:ok, results ++ remaining_results}

      {:ok, %{"Results" => results}} ->
        {:ok, results}

      {:error, reason} = error ->
        Logger.error("RealtorCa: Failed to fetch page 1: #{inspect(reason)}")
        error
    end
  end

  @impl true
  def parse_listing(raw) do
    # TODO: Map raw Realtor.ca JSON fields to listing params
    Logger.info("RealtorCa.parse_listing called with: #{inspect(Map.keys(raw))}")

    {:ok,
     %{
       address: Map.get(raw, "Address"),
       price: Map.get(raw, "Price"),
       bedrooms: Map.get(raw, "Bedrooms"),
       bathrooms: Map.get(raw, "Bathrooms"),
       sqft: Map.get(raw, "SizeInterior"),
       listing_url: Map.get(raw, "Url"),
       listing_source: "realtor_ca",
       status: "active",
       lat: Map.get(raw, "Latitude"),
       lng: Map.get(raw, "Longitude")
     }}
  end

  defp fetch_remaining_pages(start_page, total_pages, records_per_page)
       when start_page > total_pages do
    _ = records_per_page
    []
  end

  defp fetch_remaining_pages(start_page, total_pages, records_per_page) do
    Enum.reduce(start_page..total_pages, [], fn page, acc ->
      Process.sleep(@rate_limit_ms)

      case fetch_page(page, records_per_page) do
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

  defp fetch_page(page, records_per_page) do
    params = build_params(page, records_per_page)

    case Req.post(@api_url,
           form: params,
           headers: [{"user-agent", @user_agent}],
           receive_timeout: 30_000
         ) do
      {:ok, %Req.Response{status: 200, body: body}} when is_map(body) ->
        {:ok, body}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build_params(page, records_per_page) do
    [
      {"CultureId", "1"},
      {"ApplicationId", "1"},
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
