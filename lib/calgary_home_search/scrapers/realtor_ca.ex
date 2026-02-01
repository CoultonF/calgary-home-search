defmodule CalgaryHomeSearch.Scrapers.RealtorCa do
  @moduledoc """
  Scraper adapter for Realtor.ca listings using Playwright browser automation.

  Runs two search passes: 'For Sale' (active) and 'Recently Sold', both with
  Calgary filters (price $700K-$850K, residential property types). Extracts
  listing data from search result cards. Paginates by clicking the next-page
  button and waiting for content to reload. Sold listings have status set to
  "sold" with sold_price populated.
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  alias CalgaryHomeSearch.Scrapers.PlaywrightRunner

  @default_runner PlaywrightRunner

  @rate_limit_ms 3_000

  # Realtor.ca map search URL with Calgary filters:
  # - Price: $700K-$850K
  # - Property types: single family (1), townhouse/row (16)
  # - Transaction type: For Sale (2) / Recently Sold (3)
  # - Location: Calgary area bounding box
  @active_search_url "https://www.realtor.ca/map#ZoomLevel=11&LatitudeMax=51.21&LongitudeMax=-113.86&LatitudeMin=50.84&LongitudeMin=-114.32&Sort=6-D&PropertyTypeGroupID=1&TransactionTypeId=2&PriceMin=700000&PriceMax=850000&Currency=CAD"

  @sold_search_url "https://www.realtor.ca/map#ZoomLevel=11&LatitudeMax=51.21&LongitudeMax=-113.86&LatitudeMin=50.84&LongitudeMin=-114.32&Sort=6-D&PropertyTypeGroupID=1&TransactionTypeId=3&PriceMin=700000&PriceMax=850000&Currency=CAD"

  # CSS selector for Realtor.ca results container (used to wait for page load)
  @results_container_selector "[class*='listingCardList'], [class*='resultsGallery'], #listInnerContainer, .cardCon"

  # JavaScript to extract listing data from the page
  @extract_listings_js """
  (() => {
    const listings = [];
    // Try multiple possible selectors for listing cards
    const cardSelectors = [
      '[class*="listingCard"]',
      '[class*="cardCon"]',
      '.listingCard',
      '[data-testid*="listing"]',
      '.cardList .card'
    ];

    let cards = [];
    for (const sel of cardSelectors) {
      cards = document.querySelectorAll(sel);
      if (cards.length > 0) break;
    }

    cards.forEach(card => {
      try {
        const listing = {};

        // MLS ID - look for it in various places
        const mlsEl = card.querySelector('[class*="mlsNum"], [class*="mlsNumber"], [class*="MlsNumber"]');
        if (mlsEl) {
          listing.mls_id = mlsEl.textContent.trim().replace(/^MLS[®#:\\s]*/i, '');
        }

        // Address
        const addrEl = card.querySelector('[class*="address"], [class*="Address"], .cardAddress');
        if (addrEl) {
          listing.address = addrEl.textContent.trim();
        }

        // Price
        const priceEl = card.querySelector('[class*="price"], [class*="Price"], .cardPrice');
        if (priceEl) {
          listing.price_text = priceEl.textContent.trim();
        }

        // Bedrooms
        const bedEl = card.querySelector('[class*="bed"], [class*="Bed"]');
        if (bedEl) {
          listing.bedrooms_text = bedEl.textContent.trim();
        }

        // Bathrooms
        const bathEl = card.querySelector('[class*="bath"], [class*="Bath"]');
        if (bathEl) {
          listing.bathrooms_text = bathEl.textContent.trim();
        }

        // Property type
        const typeEl = card.querySelector('[class*="propertyType"], [class*="PropertyType"], [class*="buildingType"]');
        if (typeEl) {
          listing.property_type = typeEl.textContent.trim();
        }

        // Listing URL - from link element
        const linkEl = card.querySelector('a[href*="/real-estate/"]');
        if (linkEl) {
          listing.listing_url = linkEl.href;
          // Try to extract MLS from URL if not found elsewhere
          if (!listing.mls_id) {
            const urlMatch = linkEl.href.match(/\\/real-estate\\/(\\d+)\\//);
            if (urlMatch) listing.listing_id = urlMatch[1];
          }
        }

        if (listing.address || listing.mls_id || listing.listing_url) {
          listings.push(listing);
        }
      } catch(e) {
        // Skip this card on error
      }
    });

    return listings;
  })()
  """

  @check_next_page_js """
  (() => {
    const selectors = [
      '[class*="paginationNext"]:not(.disabled):not([disabled])',
      '[class*="lnkNextResultsPage"]:not(.disabled):not([disabled])',
      'a.nextBtn:not(.disabled):not([disabled])',
      'button[aria-label*="Next"]:not(:disabled)',
      'a[title*="Next"]:not(.disabled)'
    ];
    for (const sel of selectors) {
      const el = document.querySelector(sel);
      if (el) return true;
    }
    return false;
  })()
  """

  @click_next_page_js """
  (() => {
    const selectors = [
      '[class*="paginationNext"]:not(.disabled):not([disabled])',
      '[class*="lnkNextResultsPage"]:not(.disabled):not([disabled])',
      'a.nextBtn:not(.disabled):not([disabled])',
      'button[aria-label*="Next"]:not(:disabled)',
      'a[title*="Next"]:not(.disabled)'
    ];
    for (const sel of selectors) {
      const el = document.querySelector(sel);
      if (el) {
        el.click();
        return true;
      }
    }
    return false;
  })()
  """

  @impl true
  def fetch_listings(opts \\ []) do
    runner = Keyword.get(opts, :runner, @default_runner)
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)
    active_url = Keyword.get(opts, :active_search_url, @active_search_url)
    sold_url = Keyword.get(opts, :sold_search_url, @sold_search_url)

    Logger.info("RealtorCa: Starting Playwright-based fetch_listings")

    case runner.start_link(Keyword.get(opts, :runner_opts, [])) do
      {:ok, pid} ->
        try do
          # Pass 1: Active (For Sale) listings
          active_results = scrape_search_results(runner, pid, active_url, rate_limit_ms, "active")

          # Rate limit between passes
          Process.sleep(rate_limit_ms)

          # Pass 2: Recently Sold listings
          sold_results = scrape_search_results(runner, pid, sold_url, rate_limit_ms, "sold")

          # Combine both passes
          {:ok, active_results ++ sold_results}
        after
          runner.stop(pid)
        end

      {:error, reason} ->
        Logger.error("RealtorCa: Failed to start PlaywrightRunner: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp scrape_search_results(runner, pid, search_url, rate_limit_ms, listing_status) do
    Logger.info("RealtorCa: Navigating to #{listing_status} search page")

    case runner.navigate(pid, search_url, timeout: 30_000) do
      {:ok, _} ->
        # Wait for results to load
        wait_for_results(runner, pid)

        # Extract listings from all pages
        case extract_all_pages(runner, pid, rate_limit_ms, [], 1) do
          {:ok, listings} ->
            # Tag each listing with status
            Enum.map(listings, fn listing ->
              Map.put(listing, "_status", listing_status)
            end)

          _ ->
            []
        end

      {:error, reason} ->
        Logger.error(
          "RealtorCa: Failed to navigate to #{listing_status} search page: #{inspect(reason)}"
        )

        []
    end
  end

  defp wait_for_results(runner, pid) do
    # Try to wait for results container, but don't fail if it times out
    case runner.wait_for_selector(pid, @results_container_selector, timeout: 15_000) do
      {:ok, _} ->
        Logger.debug("RealtorCa: Results container found")
        :ok

      {:error, _} ->
        # Try a shorter wait — results may already be loaded
        Logger.debug("RealtorCa: Results container not found with primary selector, continuing")
        :ok
    end
  end

  defp extract_all_pages(runner, pid, rate_limit_ms, acc, page_num) do
    Logger.info("RealtorCa: Extracting listings from page #{page_num}")

    case runner.evaluate(pid, @extract_listings_js) do
      {:ok, listings} when is_list(listings) and length(listings) > 0 ->
        Logger.info("RealtorCa: Found #{length(listings)} listings on page #{page_num}")
        all_listings = acc ++ listings

        # Check for next page
        case runner.evaluate(pid, @check_next_page_js) do
          {:ok, true} ->
            # Click next page with rate limiting
            Process.sleep(rate_limit_ms)

            case runner.evaluate(pid, @click_next_page_js) do
              {:ok, true} ->
                # Wait for new results to load
                Process.sleep(rate_limit_ms)
                wait_for_results(runner, pid)
                extract_all_pages(runner, pid, rate_limit_ms, all_listings, page_num + 1)

              _ ->
                Logger.info("RealtorCa: Could not click next page, stopping at page #{page_num}")
                {:ok, all_listings}
            end

          _ ->
            Logger.info("RealtorCa: No more pages, stopping at page #{page_num}")
            {:ok, all_listings}
        end

      {:ok, listings} when is_list(listings) ->
        Logger.info("RealtorCa: No listings found on page #{page_num}")
        {:ok, acc}

      {:ok, _} ->
        Logger.warning("RealtorCa: Unexpected result from listing extraction on page #{page_num}")
        {:ok, acc}

      {:error, reason} ->
        Logger.error(
          "RealtorCa: Failed to extract listings on page #{page_num}: #{inspect(reason)}"
        )

        {:ok, acc}
    end
  end

  @impl true
  def parse_listing(raw) when is_map(raw) do
    address = Map.get(raw, "address")
    price = parse_price(Map.get(raw, "price_text"))
    bedrooms = parse_integer(Map.get(raw, "bedrooms_text"))
    bathrooms = parse_float(Map.get(raw, "bathrooms_text"))
    property_type = Map.get(raw, "property_type")
    mls_id = Map.get(raw, "mls_id")
    listing_url = build_listing_url(raw)
    status = Map.get(raw, "_status", "active")

    # For sold listings, the displayed price is the sold price
    {listing_price, sold_price} =
      if status == "sold" do
        {price, price}
      else
        {price, nil}
      end

    {:ok,
     %{
       address: address,
       price: listing_price,
       bedrooms: bedrooms,
       bathrooms: bathrooms,
       sqft: nil,
       listing_url: listing_url,
       listing_source: "realtor_ca",
       status: status,
       lat: nil,
       lng: nil,
       mls_id: mls_id,
       property_type: property_type,
       sold_price: sold_price
     }}
  end

  defp build_listing_url(raw) do
    cond do
      url = Map.get(raw, "listing_url") ->
        if String.starts_with?(url, "http") do
          url
        else
          "https://www.realtor.ca" <> url
        end

      id = Map.get(raw, "listing_id") ->
        "https://www.realtor.ca/real-estate/#{id}"

      mls = Map.get(raw, "mls_id") ->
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
    case value |> String.replace(~r/[^0-9]/, "") |> Integer.parse() do
      {int, _} -> int
      :error -> nil
    end
  end

  defp parse_integer(value) when is_integer(value), do: value
  defp parse_integer(_), do: nil

  defp parse_float(nil), do: nil

  defp parse_float(value) when is_binary(value) do
    cleaned = String.replace(value, ~r/[^0-9.]/, "")

    case Float.parse(cleaned) do
      {float, _} -> float
      :error -> nil
    end
  end

  defp parse_float(value) when is_float(value), do: value
  defp parse_float(value) when is_integer(value), do: value * 1.0
  defp parse_float(_), do: nil
end
