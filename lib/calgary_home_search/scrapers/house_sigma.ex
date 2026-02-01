defmodule CalgaryHomeSearch.Scrapers.HouseSigma do
  @moduledoc """
  Scraper adapter for HouseSigma listings using Playwright browser automation.

  Logs into HouseSigma with email/password credentials, then navigates to
  Calgary search with filters for price $700K-$850K and house types: detached,
  semi-detached, townhouse (excluding condos, apartments). Extracts listing data
  from search result cards via JavaScript evaluation. Paginates through all
  result pages.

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
  @search_url "https://housesigma.com/web/en/map?province=AB&city_id=267&municipality_id=0&community_id=0&house_type=D.,S.,R.&list_price_min=700000&list_price_max=850000&listing_days=0&sold_days=0&open_house_only=false&virtual_tour_only=false"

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

  @impl true
  def fetch_listings(opts \\ []) do
    runner = Keyword.get(opts, :runner, @default_runner)
    rate_limit_ms = Keyword.get(opts, :rate_limit_ms, @rate_limit_ms)
    config = Keyword.get(opts, :config, default_config())
    search_url = Keyword.get(opts, :search_url, @search_url)

    Logger.info("HouseSigma: Starting Playwright-based fetch_listings")

    case runner.start_link(Keyword.get(opts, :runner_opts, [])) do
      {:ok, pid} ->
        try do
          # Step 1: Login (if credentials available)
          login_result = do_login(runner, pid, config, rate_limit_ms)

          case login_result do
            {:ok, _} ->
              # Step 2: Navigate to search and extract listings
              results = scrape_search_results(runner, pid, search_url, rate_limit_ms)
              {:ok, results}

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
    lat = parse_float(Map.get(raw, "lat"))
    lng = parse_float(Map.get(raw, "lng"))
    listing_url = build_listing_url(raw)

    mls_id = Map.get(raw, "mls")

    sold_price =
      if status == "sold",
        do: parse_price(Map.get(raw, "sold_price") || Map.get(raw, "list_price")),
        else: nil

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
       mls_id: mls_id,
       sold_price: sold_price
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

  defp scrape_search_results(runner, pid, search_url, rate_limit_ms) do
    Logger.info("HouseSigma: Navigating to search page")

    case runner.navigate(pid, search_url, timeout: 30_000) do
      {:ok, _} ->
        # Wait for results to load
        wait_for_results(runner, pid)

        # Extract listings from all pages
        case extract_all_pages(runner, pid, rate_limit_ms, [], 1) do
          {:ok, listings} ->
            # Tag each listing with active status
            Enum.map(listings, fn listing ->
              Map.put_new(listing, "_status", "active")
            end)

          _ ->
            []
        end

      {:error, reason} ->
        Logger.error("HouseSigma: Failed to navigate to search page: #{inspect(reason)}")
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
