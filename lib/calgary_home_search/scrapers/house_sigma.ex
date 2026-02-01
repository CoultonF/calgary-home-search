defmodule CalgaryHomeSearch.Scrapers.HouseSigma do
  @moduledoc """
  Scraper adapter for HouseSigma listings using Playwright browser automation.

  Logs into HouseSigma with email/password credentials, then runs two search
  passes: active (For Sale) and sold (last 6 months) listings. For each listing
  stub, navigates to the detail page to extract comprehensive property data
  including sold history timeline. Uses a single browser session throughout.

  ## Configuration

  Set the following environment variables (or configure in `config/runtime.exs`):

    - `HOUSE_SIGMA_EMAIL` — HouseSigma account email
    - `HOUSE_SIGMA_PASSWORD` — HouseSigma account password
  """

  @behaviour CalgaryHomeSearch.Scrapers.Scraper

  require Logger

  alias CalgaryHomeSearch.Scrapers.PlaywrightRunner

  @default_runner PlaywrightRunner

  @rate_limit_ms 3_000

  # HouseSigma URLs
  @login_url "https://housesigma.com/web/en/user/login"
  @active_search_url "https://housesigma.com/web/en/map?province=AB&city_id=267&municipality_id=0&community_id=0&house_type=D.,S.,R.&list_price_min=700000&list_price_max=850000&listing_days=0&sold_days=0&open_house_only=false&virtual_tour_only=false"
  @sold_search_url "https://housesigma.com/web/en/map?province=AB&city_id=267&municipality_id=0&community_id=0&house_type=D.,S.,R.&list_price_min=700000&list_price_max=850000&listing_days=0&sold_days=180&open_house_only=false&virtual_tour_only=false&status=sold"

  # CSS selector for the results container
  @results_container_selector ".listing-card, [class*='listing-card'], [class*='listingCard'], .list-item, .property-card"

  # JavaScript to fill login form and submit
  @login_js """
  ((email, password) => {
    // Try multiple selectors for email input
    const emailSelectors = [
      'input[type="email"]',
      'input[name="email"]',
      'input[placeholder*="email" i]',
      'input[placeholder*="Email" i]',
      '#email',
      '#login-email'
    ];
    const passSelectors = [
      'input[type="password"]',
      'input[name="password"]',
      'input[placeholder*="password" i]',
      '#password',
      '#login-password'
    ];
    const submitSelectors = [
      'button[type="submit"]',
      'button.login-btn',
      'button[class*="login"]',
      'button[class*="submit"]',
      'input[type="submit"]',
      'form button:not([type="button"])'
    ];

    let emailInput = null;
    for (const sel of emailSelectors) {
      emailInput = document.querySelector(sel);
      if (emailInput) break;
    }

    let passInput = null;
    for (const sel of passSelectors) {
      passInput = document.querySelector(sel);
      if (passInput) break;
    }

    let submitBtn = null;
    for (const sel of submitSelectors) {
      submitBtn = document.querySelector(sel);
      if (submitBtn) break;
    }

    if (!emailInput) return {error: 'email_input_not_found'};
    if (!passInput) return {error: 'password_input_not_found'};
    if (!submitBtn) return {error: 'submit_button_not_found'};

    // Set values using native input setter to trigger React/Vue change detection
    const nativeInputValueSetter = Object.getOwnPropertyDescriptor(
      window.HTMLInputElement.prototype, 'value'
    ).set;
    nativeInputValueSetter.call(emailInput, email);
    emailInput.dispatchEvent(new Event('input', {bubbles: true}));
    emailInput.dispatchEvent(new Event('change', {bubbles: true}));

    nativeInputValueSetter.call(passInput, password);
    passInput.dispatchEvent(new Event('input', {bubbles: true}));
    passInput.dispatchEvent(new Event('change', {bubbles: true}));

    submitBtn.click();
    return {success: true};
  })
  """

  # JavaScript to extract listing data from search results
  @extract_listings_js """
  (() => {
    const listings = [];
    const cardSelectors = [
      '.listing-card',
      '[class*="listing-card"]',
      '[class*="listingCard"]',
      '.list-item',
      '.property-card',
      '[class*="property-card"]',
      '[data-listing-id]'
    ];

    let cards = [];
    for (const sel of cardSelectors) {
      cards = document.querySelectorAll(sel);
      if (cards.length > 0) break;
    }

    cards.forEach(card => {
      try {
        const listing = {};

        // MLS ID
        const mlsEl = card.querySelector('[class*="mls"], [class*="MLS"]');
        if (mlsEl) {
          listing.mls = mlsEl.textContent.trim().replace(/^MLS[®#:\\s]*/i, '');
        }

        // Address
        const addrEl = card.querySelector('[class*="address"], [class*="Address"], .addr');
        if (addrEl) {
          listing.address = addrEl.textContent.trim();
        }

        // Price — look for list price or sold price
        const priceEl = card.querySelector('[class*="price"], [class*="Price"]');
        if (priceEl) {
          const priceText = priceEl.textContent.trim();
          listing.list_price = priceText;
        }

        // Bedrooms
        const bedEl = card.querySelector('[class*="bed"], [class*="Bed"]');
        if (bedEl) {
          listing.bedroom = bedEl.textContent.trim();
        }

        // Bathrooms
        const bathEl = card.querySelector('[class*="bath"], [class*="Bath"]');
        if (bathEl) {
          listing.bathroom = bathEl.textContent.trim();
        }

        // Property type
        const typeEl = card.querySelector('[class*="type"], [class*="Type"]');
        if (typeEl) {
          listing.property_type = typeEl.textContent.trim();
        }

        // Square footage
        const sqftEl = card.querySelector('[class*="area"], [class*="sqft"], [class*="size"]');
        if (sqftEl) {
          listing.house_area = sqftEl.textContent.trim();
        }

        // Listing ID — from data attribute or link
        const listingId = card.getAttribute('data-listing-id') || card.dataset?.listingId;
        if (listingId) {
          listing.id_listing = listingId;
        }

        // Link element for listing URL
        const linkEl = card.querySelector('a[href*="listing"]');
        if (linkEl) {
          const href = linkEl.href;
          if (!listing.id_listing) {
            const match = href.match(/id_listing=([^&]+)/);
            if (match) listing.id_listing = match[1];
          }
        }

        // Lat/Lng from data attributes
        if (card.dataset?.lat) listing.lat = card.dataset.lat;
        if (card.dataset?.lng) listing.lng = card.dataset.lng;

        if (listing.address || listing.mls || listing.id_listing) {
          listings.push(listing);
        }
      } catch(e) {
        // Skip this card on error
      }
    });

    return listings;
  })()
  """

  # JavaScript to check for next page button
  @check_next_page_js """
  (() => {
    const selectors = [
      'button.next-page:not(:disabled):not(.disabled)',
      '[class*="pagination"] a.next:not(.disabled)',
      '[class*="pagination"] button:last-child:not(:disabled)',
      'a[aria-label="Next"]:not(.disabled)',
      'button[aria-label="Next"]:not(:disabled)',
      '.pagination .next:not(.disabled)',
      'li.next:not(.disabled) a'
    ];
    for (const sel of selectors) {
      const el = document.querySelector(sel);
      if (el) return true;
    }
    return false;
  })()
  """

  # JavaScript to click next page button
  @click_next_page_js """
  (() => {
    const selectors = [
      'button.next-page:not(:disabled):not(.disabled)',
      '[class*="pagination"] a.next:not(.disabled)',
      '[class*="pagination"] button:last-child:not(:disabled)',
      'a[aria-label="Next"]:not(.disabled)',
      'button[aria-label="Next"]:not(:disabled)',
      '.pagination .next:not(.disabled)',
      'li.next:not(.disabled) a'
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

  # JavaScript to extract detail page data from a HouseSigma listing page
  @extract_detail_js """
  (() => {
    const detail = {};

    function getText(selectors) {
      for (const sel of (Array.isArray(selectors) ? selectors : [selectors])) {
        const el = document.querySelector(sel);
        if (el && el.textContent.trim()) return el.textContent.trim();
      }
      return null;
    }

    function getDetailValue(label) {
      const allEls = document.querySelectorAll('[class*="detail"] li, [class*="info"] li, [class*="spec"] li, [class*="feature"] li, .property-info li, .listing-detail li, [class*="propertyDetail"] li, table td, table th');
      for (const el of allEls) {
        const text = el.textContent;
        if (text && text.toLowerCase().includes(label.toLowerCase())) {
          const valEl = el.querySelector('span:last-child, strong, [class*="value"], b');
          if (valEl) return valEl.textContent.trim();
          const parts = text.split(/[:\\|]/);
          if (parts.length > 1) return parts.slice(1).join(':').trim();
          return text.replace(new RegExp(label, 'i'), '').trim();
        }
      }
      return null;
    }

    // Full address
    detail.address = getText([
      '[class*="address"], [class*="Address"]',
      'h1[class*="title"], h2[class*="title"]',
      '[class*="listing-address"]'
    ]);

    // Price
    detail.price_text = getText([
      '[class*="list-price"], [class*="listPrice"], [class*="listing-price"]',
      '[class*="price"]:not([class*="sold"]):not([class*="history"])'
    ]);

    // Sold price
    detail.sold_price_text = getText([
      '[class*="sold-price"], [class*="soldPrice"], [class*="SoldPrice"]',
      '[class*="sold_price"]'
    ]) || getDetailValue('sold price') || getDetailValue('sold for');

    // Sold date
    detail.sold_date_text = getDetailValue('sold date') || getDetailValue('sold on') || getDetailValue('closing date');

    // MLS number
    const mlsText = getText([
      '[class*="mls"], [class*="MLS"]',
      '[class*="mlsNum"]'
    ]);
    if (mlsText) {
      detail.mls = mlsText.replace(/^MLS[®#:\\s]*/i, '').trim();
    }

    // Bedrooms
    detail.bedroom = getDetailValue('bedroom') || getDetailValue('bed') || getText('[class*="bed"], [class*="Bed"]');

    // Bathrooms
    detail.bathroom = getDetailValue('bathroom') || getDetailValue('bath') || getText('[class*="bath"], [class*="Bath"]');

    // Square footage
    detail.house_area = getDetailValue('size') || getDetailValue('area') || getDetailValue('sqft') || getDetailValue('sq ft') || getText('[class*="area"], [class*="sqft"]');

    // Lot size
    detail.lot_size_text = getDetailValue('lot size') || getDetailValue('lot area') || getDetailValue('land size') || getDetailValue('lot');

    // Year built
    detail.year_built_text = getDetailValue('year built') || getDetailValue('built in') || getDetailValue('built');

    // Property tax
    detail.property_tax_text = getDetailValue('tax') || getDetailValue('property tax');

    // Parking
    detail.parking_text = getDetailValue('parking') || getDetailValue('garage');

    // Days on market
    detail.days_on_market_text = getDetailValue('days on market') || getDetailValue('dom') || getDetailValue('listed');

    // Property type
    detail.property_type = getDetailValue('property type') || getDetailValue('building type') || getDetailValue('type') || getText('[class*="propertyType"], [class*="buildingType"]');

    // Original list price
    detail.original_list_price_text = getDetailValue('original price') || getDetailValue('original list') || getDetailValue('list price');

    // Lat/Lng — from data attributes, JSON-LD, or script content
    const mapEl = document.querySelector('[data-lat], [data-lng]');
    if (mapEl) {
      detail.lat = mapEl.dataset.lat;
      detail.lng = mapEl.dataset.lng;
    }

    if (!detail.lat) {
      const jsonLdScripts = document.querySelectorAll('script[type="application/ld+json"]');
      for (const script of jsonLdScripts) {
        try {
          const data = JSON.parse(script.textContent);
          if (data.geo) {
            detail.lat = parseFloat(data.geo.latitude);
            detail.lng = parseFloat(data.geo.longitude);
          }
        } catch(e) {}
      }
    }

    if (!detail.lat) {
      const scripts = document.querySelectorAll('script:not([src])');
      for (const script of scripts) {
        const text = script.textContent;
        const latMatch = text.match(/["']latitude["']\\s*:\\s*([0-9.-]+)/i);
        const lngMatch = text.match(/["']longitude["']\\s*:\\s*([0-9.-]+)/i);
        if (latMatch && lngMatch) {
          detail.lat = parseFloat(latMatch[1]);
          detail.lng = parseFloat(lngMatch[1]);
          break;
        }
      }
    }

    // Price/sold history timeline
    detail.price_history = [];
    const historySelectors = [
      '[class*="price-history"] tr, [class*="priceHistory"] tr, [class*="PriceHistory"] tr',
      '[class*="sold-history"] li, [class*="soldHistory"] li',
      '[class*="history"] [class*="row"], [class*="history"] [class*="item"]',
      '[class*="timeline"] [class*="item"], [class*="timeline"] li'
    ];
    for (const sel of historySelectors) {
      const rows = document.querySelectorAll(sel);
      if (rows.length > 0) {
        rows.forEach(row => {
          try {
            const dateEl = row.querySelector('[class*="date"], td:first-child, [class*="time"]');
            const priceEl = row.querySelector('[class*="price"], td:last-child, [class*="amount"]');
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
    config = Keyword.get(opts, :config, default_config())
    active_url = Keyword.get(opts, :active_search_url, @active_search_url)
    sold_url = Keyword.get(opts, :sold_search_url, @sold_search_url)
    fetch_details? = Keyword.get(opts, :fetch_details, true)

    Logger.info("HouseSigma: Starting Playwright-based fetch_listings")

    case runner.start_link(Keyword.get(opts, :runner_opts, [])) do
      {:ok, pid} ->
        try do
          # Step 1: Login (if credentials available)
          login_result = do_login(runner, pid, config, rate_limit_ms)

          case login_result do
            {:ok, _} ->
              # Step 2: Active listings search
              active_results =
                scrape_search_results(runner, pid, active_url, rate_limit_ms, "active")

              # Rate limit between passes
              Process.sleep(rate_limit_ms)

              # Step 3: Sold listings search (last 6 months)
              sold_results =
                scrape_search_results(runner, pid, sold_url, rate_limit_ms, "sold")

              # Step 4: Combine both passes
              all_stubs = active_results ++ sold_results

              # Step 5: Fetch detail pages for each listing (same browser session)
              enriched =
                if fetch_details? and length(all_stubs) > 0 do
                  fetch_details_for_listings(runner, pid, all_stubs, rate_limit_ms)
                else
                  all_stubs
                end

              {:ok, enriched}

            {:error, reason} ->
              Logger.error(
                "HouseSigma: Login failed: #{inspect(reason)}, returning empty results"
              )

              {:ok, []}
          end
        after
          runner.stop(pid)
        end

      {:error, reason} ->
        Logger.error("HouseSigma: Failed to start PlaywrightRunner: #{inspect(reason)}")
        {:error, reason}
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
    lat = parse_coordinate(Map.get(raw, "lat"))
    lng = parse_coordinate(Map.get(raw, "lng"))
    listing_url = build_listing_url(raw)

    mls_id = Map.get(raw, "mls")

    # Detail page fields
    lot_size_sqft = parse_lot_size(Map.get(raw, "lot_size_text"))
    year_built = parse_integer(Map.get(raw, "year_built_text"))
    property_tax = parse_price(Map.get(raw, "property_tax_text"))
    parking_spaces = parse_integer(Map.get(raw, "parking_text"))
    days_on_market = parse_integer(Map.get(raw, "days_on_market_text"))
    property_type = Map.get(raw, "property_type")
    original_list_price = parse_price(Map.get(raw, "original_list_price_text"))
    sold_date = parse_date(Map.get(raw, "sold_date_text"))
    price_history = parse_price_history(Map.get(raw, "price_history"))

    # For sold listings, prefer detail page sold_price_text over card price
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
       listing_source: "house_sigma",
       status: status,
       lat: lat,
       lng: lng,
       mls_id: mls_id,
       sold_price: sold_price,
       property_type: property_type,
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

  # --- Private: Login ---

  defp do_login(runner, pid, config, rate_limit_ms) do
    email = Keyword.get(config, :email)
    password = Keyword.get(config, :password)

    if valid_credential?(email) and valid_credential?(password) do
      Logger.info("HouseSigma: Navigating to login page")

      case runner.navigate(pid, @login_url, timeout: 30_000) do
        {:ok, _} ->
          # Wait for the login form to load
          runner.wait_for_selector(pid, "input[type=\"email\"], input[name=\"email\"]",
            timeout: 15_000
          )

          # Fill and submit the login form via JS
          login_expression = "#{@login_js}(#{Jason.encode!(email)}, #{Jason.encode!(password)})"

          case runner.evaluate(pid, login_expression) do
            {:ok, %{"success" => true}} ->
              # Wait for login to complete (page navigation or dashboard element)
              Process.sleep(rate_limit_ms)
              Logger.info("HouseSigma: Login form submitted successfully")
              {:ok, :logged_in}

            {:ok, %{"error" => error}} ->
              Logger.error("HouseSigma: Login form error: #{error}")
              {:error, {:login_form_error, error}}

            {:error, reason} ->
              Logger.error("HouseSigma: Login evaluation failed: #{inspect(reason)}")
              {:error, {:login_eval_failed, reason}}

            other ->
              Logger.warning("HouseSigma: Unexpected login result: #{inspect(other)}")
              {:error, :unexpected_login_result}
          end

        {:error, reason} ->
          Logger.error("HouseSigma: Failed to navigate to login page: #{inspect(reason)}")
          {:error, {:navigation_failed, reason}}
      end
    else
      Logger.warning("HouseSigma: No credentials configured, cannot log in")
      {:error, :no_credentials}
    end
  end

  defp valid_credential?(val), do: is_binary(val) and val != ""

  # --- Private: Search results scraping ---

  defp scrape_search_results(runner, pid, search_url, rate_limit_ms, listing_status) do
    Logger.info("HouseSigma: Navigating to #{listing_status} search page")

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
          "HouseSigma: Failed to navigate to #{listing_status} search page: #{inspect(reason)}"
        )

        []
    end
  end

  defp wait_for_results(runner, pid) do
    case runner.wait_for_selector(pid, @results_container_selector, timeout: 15_000) do
      {:ok, _} ->
        Logger.debug("HouseSigma: Results container found")
        :ok

      {:error, _} ->
        Logger.debug("HouseSigma: Results container not found, continuing")
        :ok
    end
  end

  defp extract_all_pages(runner, pid, rate_limit_ms, acc, page_num) do
    Logger.info("HouseSigma: Extracting listings from page #{page_num}")

    case runner.evaluate(pid, @extract_listings_js) do
      {:ok, listings} when is_list(listings) and length(listings) > 0 ->
        Logger.info("HouseSigma: Found #{length(listings)} listings on page #{page_num}")
        all_listings = acc ++ listings

        # Check for next page
        case runner.evaluate(pid, @check_next_page_js) do
          {:ok, true} ->
            # Click next page with rate limiting
            Process.sleep(rate_limit_ms)

            case runner.evaluate(pid, @click_next_page_js) do
              {:ok, true} ->
                Process.sleep(rate_limit_ms)
                wait_for_results(runner, pid)
                extract_all_pages(runner, pid, rate_limit_ms, all_listings, page_num + 1)

              _ ->
                Logger.info("HouseSigma: Could not click next page, stopping at page #{page_num}")

                {:ok, all_listings}
            end

          _ ->
            Logger.info("HouseSigma: No more pages, stopping at page #{page_num}")
            {:ok, all_listings}
        end

      {:ok, listings} when is_list(listings) ->
        Logger.info("HouseSigma: No listings found on page #{page_num}")
        {:ok, acc}

      {:ok, _} ->
        Logger.warning(
          "HouseSigma: Unexpected result from listing extraction on page #{page_num}"
        )

        {:ok, acc}

      {:error, reason} ->
        Logger.error(
          "HouseSigma: Failed to extract listings on page #{page_num}: #{inspect(reason)}"
        )

        {:ok, acc}
    end
  end

  # --- Private: Detail page extraction ---

  defp fetch_details_for_listings(runner, pid, stubs, rate_limit_ms) do
    Logger.info("HouseSigma: Fetching detail pages for #{length(stubs)} listings")

    stubs
    |> Enum.with_index(1)
    |> Enum.map(fn {stub, index} ->
      # Rate limit between detail page requests
      if index > 1, do: Process.sleep(rate_limit_ms)

      listing_url = build_listing_url(stub)

      if listing_url do
        case fetch_detail_page(runner, pid, listing_url, index, length(stubs)) do
          {:ok, detail_data} ->
            merge_detail_into_stub(stub, detail_data)

          {:error, _reason} ->
            stub
        end
      else
        Logger.debug("HouseSigma: Listing #{index} has no URL, skipping detail page")
        stub
      end
    end)
  end

  defp fetch_detail_page(runner, pid, url, index, total) do
    Logger.info("HouseSigma: Fetching detail page #{index}/#{total}: #{url}")

    case runner.navigate(pid, url, timeout: 30_000) do
      {:ok, _} ->
        # Wait for content to load
        runner.wait_for_selector(
          pid,
          "[class*='detail'], [class*='listing-detail'], [class*='property-info'], [class*='listingDetail']",
          timeout: 15_000
        )

        # Extract detail data
        case runner.evaluate(pid, @extract_detail_js) do
          {:ok, detail} when is_map(detail) ->
            Logger.debug("HouseSigma: Successfully extracted detail for listing #{index}")
            {:ok, detail}

          {:ok, _} ->
            Logger.warning("HouseSigma: Unexpected detail extraction result for listing #{index}")

            {:error, :unexpected_result}

          {:error, reason} ->
            Logger.warning(
              "HouseSigma: Failed to extract detail for listing #{index}: #{inspect(reason)}"
            )

            {:error, reason}
        end

      {:error, reason} ->
        Logger.warning(
          "HouseSigma: Failed to load detail page #{index}/#{total} (#{url}): #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  defp merge_detail_into_stub(stub, detail) do
    # Detail data merged into stub — stub values preserved, detail adds new fields
    Enum.reduce(detail, stub, fn
      {_key, nil}, acc -> acc
      {_key, []}, acc -> acc
      {key, value}, acc -> Map.put_new(acc, key, value)
    end)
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
    cond do
      String.contains?(String.downcase(value), "acre") ->
        case value |> String.replace(~r/[^0-9.]/, "") |> Float.parse() do
          {acres, _} -> round(acres * 43_560)
          :error -> nil
        end

      true ->
        parse_integer_from_text(value)
    end
  end

  defp parse_lot_size(value) when is_integer(value), do: value
  defp parse_lot_size(_), do: nil

  defp parse_integer_from_text(value) when is_binary(value) do
    case value |> String.replace(~r/[^0-9]/, "") |> Integer.parse() do
      {int, _} -> int
      :error -> nil
    end
  end

  defp parse_date(nil), do: nil

  defp parse_date(value) when is_binary(value) do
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

      # "Month DD, YYYY" or text dates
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

  defp default_config do
    Application.get_env(:calgary_home_search, __MODULE__, [])
  end
end
