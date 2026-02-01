defmodule CalgaryHomeSearch.Scrapers.RealtorCa do
  @moduledoc """
  Scraper adapter for Realtor.ca listings using Playwright browser automation.

  Runs two search passes: 'For Sale' (active) and 'Recently Sold', both with
  Calgary filters (price $700K-$850K, residential property types). Extracts
  listing data from search result cards. Paginates by clicking the next-page
  button and waiting for content to reload. Sold listings have status set to
  "sold" with sold_price populated.

  After search results are collected, navigates to each listing's detail page
  to extract comprehensive property data: sqft, lot size, year built, property
  tax, parking, days on market, lat/lng coordinates, and price history.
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

  # JavaScript to extract detail page data from a Realtor.ca listing page
  @extract_detail_js """
  (() => {
    const detail = {};

    // Helper to get text content from first matching selector
    function getText(selectors) {
      for (const sel of (Array.isArray(selectors) ? selectors : [selectors])) {
        const el = document.querySelector(sel);
        if (el && el.textContent.trim()) return el.textContent.trim();
      }
      return null;
    }

    // Helper to extract from property detail rows/items
    function getDetailValue(label) {
      // Look for label-value pairs in property details sections
      const allEls = document.querySelectorAll('[class*="propertyDetail"] li, [class*="listingDetail"] li, [class*="property-detail"] li, .propertyDetailsSectionContent li, [class*="buildingInfo"] li, [class*="landInfo"] li');
      for (const el of allEls) {
        const text = el.textContent;
        if (text && text.toLowerCase().includes(label.toLowerCase())) {
          // Try to get value from a span/strong after the label
          const valEl = el.querySelector('span:last-child, strong, [class*="value"]');
          if (valEl) return valEl.textContent.trim();
          // Otherwise try to extract from the full text
          const parts = text.split(/:\\s*/);
          if (parts.length > 1) return parts.slice(1).join(':').trim();
          return text.replace(new RegExp(label, 'i'), '').trim();
        }
      }
      return null;
    }

    // Full address
    detail.address = getText([
      '[class*="listingAddress"], [class*="propertyAddress"]',
      'h1[class*="address"], [itemprop="streetAddress"]',
      '[data-testid*="address"]'
    ]);

    // Price
    detail.price_text = getText([
      '[class*="listingPrice"], [class*="propertyPrice"]',
      '[itemprop="price"]',
      '[class*="price"]:not([class*="history"])'
    ]);

    // MLS number
    const mlsText = getText([
      '[class*="mlsNum"], [class*="MlsNumber"], [class*="mlsNumber"]',
      '[class*="listingId"]'
    ]);
    if (mlsText) {
      detail.mls_id = mlsText.replace(/^MLS[®#:\\s]*/i, '').trim();
    }

    // Bedrooms
    detail.bedrooms_text = getDetailValue('bedroom') || getText('[class*="bed"], [class*="Bed"]');

    // Bathrooms
    detail.bathrooms_text = getDetailValue('bathroom') || getText('[class*="bath"], [class*="Bath"]');

    // Square footage
    detail.sqft_text = getDetailValue('size') || getDetailValue('area') || getDetailValue('sqft') || getDetailValue('sq ft');

    // Lot size
    detail.lot_size_text = getDetailValue('lot size') || getDetailValue('lot area') || getDetailValue('land size');

    // Year built
    detail.year_built_text = getDetailValue('year built') || getDetailValue('built in') || getDetailValue('year');

    // Property tax
    detail.property_tax_text = getDetailValue('tax') || getDetailValue('property tax');

    // Parking
    detail.parking_text = getDetailValue('parking') || getDetailValue('garage');

    // Days on market
    detail.days_on_market_text = getDetailValue('days on market') || getDetailValue('dom') || getDetailValue('listed');

    // Property type
    detail.property_type = getDetailValue('property type') || getDetailValue('building type') || getDetailValue('type') || getText('[class*="propertyType"], [class*="buildingType"]');

    // Sold price (if present on detail page)
    detail.sold_price_text = getText([
      '[class*="soldPrice"], [class*="SoldPrice"]',
      '[class*="sold-price"]'
    ]) || getDetailValue('sold price') || getDetailValue('sold for');

    // Sold date
    detail.sold_date_text = getDetailValue('sold date') || getDetailValue('sold on') || getDetailValue('closing date');

    // Original list price
    detail.original_list_price_text = getDetailValue('original price') || getDetailValue('original list') || getDetailValue('list price');

    // Lat/Lng — try JSON-LD, meta tags, or embedded map data
    // Method 1: JSON-LD structured data
    const jsonLdScripts = document.querySelectorAll('script[type="application/ld+json"]');
    for (const script of jsonLdScripts) {
      try {
        const data = JSON.parse(script.textContent);
        if (data.geo) {
          detail.lat = parseFloat(data.geo.latitude);
          detail.lng = parseFloat(data.geo.longitude);
        } else if (data['@graph']) {
          for (const item of data['@graph']) {
            if (item.geo) {
              detail.lat = parseFloat(item.geo.latitude);
              detail.lng = parseFloat(item.geo.longitude);
              break;
            }
          }
        }
      } catch(e) {}
    }

    // Method 2: Meta tags
    if (!detail.lat) {
      const latMeta = document.querySelector('meta[property="place:location:latitude"], meta[name="geo.position"]');
      const lngMeta = document.querySelector('meta[property="place:location:longitude"]');
      if (latMeta && lngMeta) {
        detail.lat = parseFloat(latMeta.content);
        detail.lng = parseFloat(lngMeta.content);
      } else if (latMeta && latMeta.content.includes(';')) {
        const parts = latMeta.content.split(';');
        detail.lat = parseFloat(parts[0]);
        detail.lng = parseFloat(parts[1]);
      }
    }

    // Method 3: Look for coordinates in page scripts
    if (!detail.lat) {
      const scripts = document.querySelectorAll('script:not([src])');
      for (const script of scripts) {
        const text = script.textContent;
        // Look for latitude/longitude patterns in script content
        const latMatch = text.match(/["\"]latitude["\"]\s*:\s*([0-9.-]+)/i);
        const lngMatch = text.match(/["\"]longitude["\"]\s*:\s*([0-9.-]+)/i);
        if (latMatch && lngMatch) {
          detail.lat = parseFloat(latMatch[1]);
          detail.lng = parseFloat(lngMatch[1]);
          break;
        }
      }
    }

    // Price history — look for price change entries on the page
    detail.price_history = [];
    const historySelectors = [
      '[class*="priceHistory"] tr, [class*="PriceHistory"] tr',
      '[class*="price-history"] li, [class*="priceChange"] li',
      '[class*="priceHistory"] [class*="row"], [class*="priceHistory"] [class*="item"]'
    ];
    for (const sel of historySelectors) {
      const rows = document.querySelectorAll(sel);
      if (rows.length > 0) {
        rows.forEach(row => {
          try {
            const dateEl = row.querySelector('[class*="date"], td:first-child');
            const priceEl = row.querySelector('[class*="price"], td:last-child');
            if (dateEl && priceEl) {
              detail.price_history.push({
                date: dateEl.textContent.trim(),
                price: priceEl.textContent.trim()
              });
            }
          } catch(e) {}
        });
        break;
      }
    }

    return detail;
  })()
  """

  @impl true
  def fetch_listings(opts \\ []) do
    runner = Keyword.get(opts, :runner, @default_runner)
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)
    active_url = Keyword.get(opts, :active_search_url, @active_search_url)
    sold_url = Keyword.get(opts, :sold_search_url, @sold_search_url)

    Logger.info("RealtorCa: Starting Playwright-based fetch_listings")

    fetch_details? = Keyword.get(opts, :fetch_details, true)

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
          all_stubs = active_results ++ sold_results

          # Fetch detail pages for each listing (within same browser session)
          enriched =
            if fetch_details? and length(all_stubs) > 0 do
              fetch_details_for_listings(runner, pid, all_stubs, rate_limit_ms)
            else
              all_stubs
            end

          {:ok, enriched}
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

  defp fetch_details_for_listings(runner, pid, stubs, rate_limit_ms) do
    Logger.info("RealtorCa: Fetching detail pages for #{length(stubs)} listings")

    stubs
    |> Enum.with_index(1)
    |> Enum.map(fn {stub, index} ->
      # Rate limit between detail page requests
      if index > 1, do: Process.sleep(rate_limit_ms)

      listing_url = Map.get(stub, "listing_url")

      if listing_url do
        case fetch_detail_page(runner, pid, listing_url, index, length(stubs)) do
          {:ok, detail_data} ->
            merge_detail_into_stub(stub, detail_data)

          {:error, _reason} ->
            stub
        end
      else
        Logger.debug("RealtorCa: Listing #{index} has no URL, skipping detail page")
        stub
      end
    end)
  end

  defp fetch_detail_page(runner, pid, url, index, total) do
    Logger.info("RealtorCa: Fetching detail page #{index}/#{total}: #{url}")

    case runner.navigate(pid, url, timeout: 30_000) do
      {:ok, _} ->
        # Wait for content to load
        runner.wait_for_selector(
          pid,
          "[class*='listingDetail'], [class*='propertyDetail'], [class*='listing-detail'], [itemtype*='RealEstateListing']",
          timeout: 15_000
        )

        # Extract detail data
        case runner.evaluate(pid, @extract_detail_js) do
          {:ok, detail} when is_map(detail) ->
            Logger.debug("RealtorCa: Successfully extracted detail for listing #{index}")
            {:ok, detail}

          {:ok, _} ->
            Logger.warning("RealtorCa: Unexpected detail extraction result for listing #{index}")

            {:error, :unexpected_result}

          {:error, reason} ->
            Logger.warning(
              "RealtorCa: Failed to extract detail for listing #{index}: #{inspect(reason)}"
            )

            {:error, reason}
        end

      {:error, reason} ->
        Logger.warning(
          "RealtorCa: Failed to load detail page #{index}/#{total} (#{url}): #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  defp merge_detail_into_stub(stub, detail) do
    # Detail data is merged into the stub — detail values take precedence
    # for fields that are non-nil in the detail
    Enum.reduce(detail, stub, fn
      {_key, nil}, acc -> acc
      {_key, []}, acc -> acc
      {key, value}, acc -> Map.put_new(acc, key, value)
    end)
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

    # Detail page fields
    sqft = parse_integer(Map.get(raw, "sqft_text"))
    lot_size_sqft = parse_lot_size(Map.get(raw, "lot_size_text"))
    year_built = parse_integer(Map.get(raw, "year_built_text"))
    property_tax = parse_price(Map.get(raw, "property_tax_text"))
    parking_spaces = parse_integer(Map.get(raw, "parking_text"))
    days_on_market = parse_integer(Map.get(raw, "days_on_market_text"))
    lat = parse_coordinate(Map.get(raw, "lat"))
    lng = parse_coordinate(Map.get(raw, "lng"))
    original_list_price = parse_price(Map.get(raw, "original_list_price_text"))
    sold_date = parse_date(Map.get(raw, "sold_date_text"))
    price_history = parse_price_history(Map.get(raw, "price_history"))

    # For sold listings, the displayed price is the sold price
    # If detail page has a specific sold_price, prefer that
    detail_sold_price = parse_price(Map.get(raw, "sold_price_text"))

    {listing_price, sold_price} =
      cond do
        status == "sold" and detail_sold_price ->
          {price, detail_sold_price}

        status == "sold" ->
          {price, price}

        true ->
          {price, nil}
      end

    {:ok,
     %{
       address: address,
       price: listing_price,
       bedrooms: bedrooms,
       bathrooms: bathrooms,
       sqft: sqft,
       listing_url: listing_url,
       listing_source: "realtor_ca",
       status: status,
       lat: lat,
       lng: lng,
       mls_id: mls_id,
       property_type: property_type,
       sold_price: sold_price,
       year_built: year_built,
       lot_size_sqft: lot_size_sqft,
       parking_spaces: parking_spaces,
       property_tax: property_tax,
       days_on_market: days_on_market,
       original_list_price: original_list_price,
       sold_date: sold_date,
       price_history: price_history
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

  defp parse_coordinate(nil), do: nil
  defp parse_coordinate(value) when is_float(value), do: value
  defp parse_coordinate(value) when is_integer(value), do: value * 1.0

  defp parse_coordinate(value) when is_binary(value) do
    case Float.parse(value) do
      {float, _} -> float
      :error -> nil
    end
  end

  defp parse_coordinate(_), do: nil

  defp parse_lot_size(nil), do: nil

  defp parse_lot_size(value) when is_binary(value) do
    # Lot size may contain units like "sqft", "sq ft", "acres", etc.
    # Convert acres to sqft if needed
    cond do
      String.contains?(String.downcase(value), "acre") ->
        case value |> String.replace(~r/[^0-9.]/, "") |> Float.parse() do
          {acres, _} -> round(acres * 43_560)
          :error -> nil
        end

      true ->
        parse_integer(value)
    end
  end

  defp parse_lot_size(value) when is_integer(value), do: value
  defp parse_lot_size(_), do: nil

  defp parse_date(nil), do: nil

  defp parse_date(value) when is_binary(value) do
    # Try common date formats: "2024-01-15", "Jan 15, 2024", "01/15/2024"
    value = String.trim(value)

    cond do
      # ISO format: YYYY-MM-DD
      Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, value) ->
        case Date.from_iso8601(value) do
          {:ok, date} -> date
          _ -> nil
        end

      # MM/DD/YYYY
      match = Regex.run(~r/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/, value) ->
        [_, month, day, year] = match

        case Date.new(
               String.to_integer(year),
               String.to_integer(month),
               String.to_integer(day)
             ) do
          {:ok, date} -> date
          _ -> nil
        end

      # "Month DD, YYYY" or "DD Month YYYY"
      true ->
        parse_text_date(value)
    end
  end

  defp parse_date(_), do: nil

  @months %{
    "jan" => 1,
    "feb" => 2,
    "mar" => 3,
    "apr" => 4,
    "may" => 5,
    "jun" => 6,
    "jul" => 7,
    "aug" => 8,
    "sep" => 9,
    "oct" => 10,
    "nov" => 11,
    "dec" => 12,
    "january" => 1,
    "february" => 2,
    "march" => 3,
    "april" => 4,
    "june" => 6,
    "july" => 7,
    "august" => 8,
    "september" => 9,
    "october" => 10,
    "november" => 11,
    "december" => 12
  }

  defp parse_text_date(value) do
    # Try "Month DD, YYYY" format
    case Regex.run(~r/([a-zA-Z]+)\s+(\d{1,2}),?\s+(\d{4})/, value) do
      [_, month_str, day, year] ->
        month = Map.get(@months, String.downcase(month_str))

        if month do
          case Date.new(String.to_integer(year), month, String.to_integer(day)) do
            {:ok, date} -> date
            _ -> nil
          end
        end

      nil ->
        nil
    end
  end

  defp parse_price_history(nil), do: []
  defp parse_price_history(entries) when is_list(entries), do: entries
  defp parse_price_history(_), do: []
end
