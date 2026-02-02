defmodule CalgaryHomeSearch.Scrapers.Workers.ScrapeListings do
  @moduledoc """
  Oban worker that runs scheduled scraping jobs across all configured scrapers.

  Fetches listings from both RealtorCa and HouseSigma, merges listings sharing
  the same MLS ID using priority rules, upserts the merged data, and records
  price history changes.

  ## Merge Priority

  When the same MLS ID appears from both sources:
  1. Realtor.ca preferred for address, lat, lng (official MLS source)
  2. Most recent price used (higher value assumed more recent / accurate)
  3. HouseSigma preferred for sold data (sold_price, sold_date — often has more history)
  4. Non-nil values preferred for everything else
  """

  use Oban.Worker, queue: :scrapers, max_attempts: 3, timeout: :timer.minutes(60)

  alias CalgaryHomeSearch.Listings

  require Logger

  @scrapers [
    CalgaryHomeSearch.Scrapers.RealtorCa,
    CalgaryHomeSearch.Scrapers.HouseSigma
  ]

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    run_scrapers(@scrapers)
  end

  @doc """
  Runs the full scraping pipeline for the given list of scrapers.
  Each scraper must implement the `Scraper` behaviour (`fetch_listings/1`, `parse_listing/1`).

  Accepts an optional keyword list of options passed through to each scraper's
  `fetch_listings/1`.
  """
  def run_scrapers(scrapers, scraper_opts \\ []) do
    Logger.info("ScrapeListings: Starting scraping run")

    # Step 1: Fetch and parse from each scraper, handling partial failures
    {source_listings, source_counts} = fetch_all_sources(scrapers, scraper_opts)

    # Step 2: Merge listings by MLS ID
    {merged_listings, merge_count} = merge_by_mls_id(source_listings)

    # Step 3: Upsert merged listings and record price changes
    {inserts, updates, failures} = upsert_and_record_prices(merged_listings)

    # Step 4: Assign neighbourhoods to newly upserted listings
    neighbourhood_count = assign_neighbourhoods()

    # Step 5: Log summary
    log_summary(source_counts, merge_count, inserts, updates, failures, neighbourhood_count)

    :ok
  end

  @doc """
  Merges a flat list of parsed listing maps by MLS ID.

  Listings without an mls_id are passed through unchanged. When multiple listings
  share the same mls_id, they are merged using the priority rules documented in
  the module doc.

  Returns `{merged_listings, merge_count}` where merge_count is the number of
  MLS IDs that had data from multiple sources.
  """
  def merge_by_mls_id(listings) do
    {with_mls, without_mls} = Enum.split_with(listings, &(&1[:mls_id] != nil))

    grouped = Enum.group_by(with_mls, & &1[:mls_id])

    merge_count = Enum.count(grouped, fn {_mls_id, group} -> length(group) > 1 end)

    merged =
      grouped
      |> Enum.map(fn {_mls_id, group} -> merge_listing_group(group) end)

    {merged ++ without_mls, merge_count}
  end

  @doc """
  Upserts a list of parsed listing maps and records price changes for each.

  Returns `{inserts, updates, failures}` counts.
  """
  def upsert_and_record_prices(listings) do
    # Pre-fetch existing MLS IDs to detect inserts vs updates
    existing_mls_ids =
      listings
      |> Enum.map(& &1[:mls_id])
      |> Enum.reject(&is_nil/1)
      |> then(&existing_mls_id_set/1)

    results =
      Enum.map(listings, fn params ->
        is_update = MapSet.member?(existing_mls_ids, params[:mls_id])
        upsert_params = Map.drop(params, [:price_history])

        case Listings.upsert_listing(upsert_params) do
          {:ok, listing} ->
            record_prices(listing, params)
            {:ok, listing, is_update}

          {:error, changeset} ->
            Logger.warning(
              "ScrapeListings: Failed to upsert listing #{inspect(params[:mls_id])}: #{inspect(changeset.errors)}"
            )

            {:error, changeset}
        end
      end)

    inserts = Enum.count(results, &match?({:ok, _, false}, &1))
    updates = Enum.count(results, &match?({:ok, _, true}, &1))
    failures = Enum.count(results, &match?({:error, _}, &1))

    {inserts, updates, failures}
  end

  # --- Step 1: Fetch from all sources ---

  defp fetch_all_sources(scrapers, scraper_opts) do
    results =
      Enum.map(scrapers, fn scraper ->
        scraper_name = scraper |> Module.split() |> List.last()
        Logger.info("ScrapeListings: Running scraper: #{scraper_name}")

        case scraper.fetch_listings(scraper_opts) do
          {:ok, raw_listings} ->
            parsed =
              raw_listings
              |> Enum.map(&scraper.parse_listing/1)
              |> Enum.filter(&match?({:ok, _}, &1))
              |> Enum.map(fn {:ok, params} -> params end)

            Logger.info(
              "ScrapeListings: #{scraper_name} returned #{length(raw_listings)} raw, #{length(parsed)} parsed"
            )

            {:ok, {scraper_name, parsed}}

          {:error, reason} ->
            Logger.error("ScrapeListings: #{scraper_name} failed: #{inspect(reason)}")
            {:error, {scraper_name, reason}}
        end
      end)

    source_counts =
      Enum.map(results, fn
        {:ok, {name, listings}} -> {name, length(listings)}
        {:error, {name, _}} -> {name, 0}
      end)

    all_listings =
      results
      |> Enum.filter(&match?({:ok, _}, &1))
      |> Enum.flat_map(fn {:ok, {_name, listings}} -> listings end)

    {all_listings, source_counts}
  end

  # --- Step 2: Merge logic ---

  defp merge_listing_group([single]), do: single

  defp merge_listing_group(listings) do
    realtor = Enum.find(listings, &(&1[:listing_source] == "realtor_ca"))
    house_sigma = Enum.find(listings, &(&1[:listing_source] == "house_sigma"))

    base = realtor || List.first(listings)

    # Merge non-nil values from all sources — fill in nil values in the base
    merged =
      Enum.reduce(listings, base, fn listing, acc ->
        Enum.reduce(listing, acc, fn
          {_key, nil}, inner_acc ->
            inner_acc

          {key, value}, inner_acc ->
            case Map.get(inner_acc, key) do
              nil -> Map.put(inner_acc, key, value)
              _ -> inner_acc
            end
        end)
      end)

    merged
    |> apply_realtor_priority(realtor)
    |> apply_price_priority(listings)
    |> apply_sold_data_priority(house_sigma)
  end

  defp apply_realtor_priority(merged, nil), do: merged

  defp apply_realtor_priority(merged, realtor) do
    [:address, :lat, :lng]
    |> Enum.reduce(merged, fn key, acc ->
      case Map.get(realtor, key) do
        nil -> acc
        value -> Map.put(acc, key, value)
      end
    end)
  end

  defp apply_price_priority(merged, listings) do
    prices = listings |> Enum.map(& &1[:price]) |> Enum.reject(&is_nil/1)

    if prices != [] do
      Map.put(merged, :price, Enum.max(prices))
    else
      merged
    end
  end

  defp apply_sold_data_priority(merged, nil), do: merged

  defp apply_sold_data_priority(merged, house_sigma) do
    [:sold_price, :sold_date]
    |> Enum.reduce(merged, fn key, acc ->
      case Map.get(house_sigma, key) do
        nil -> acc
        value -> Map.put(acc, key, value)
      end
    end)
  end

  defp existing_mls_id_set(mls_ids) when mls_ids == [], do: MapSet.new()

  defp existing_mls_id_set(mls_ids) do
    import Ecto.Query

    CalgaryHomeSearch.Listings.Listing
    |> where([l], l.mls_id in ^mls_ids)
    |> select([l], l.mls_id)
    |> CalgaryHomeSearch.Repo.all()
    |> MapSet.new()
  end

  # --- Step 3: Price recording ---

  defp record_prices(listing, params) do
    if params[:price] do
      Listings.record_price_change(listing.id, params[:price], "list")
    end

    if params[:sold_price] do
      Listings.record_price_change(listing.id, params[:sold_price], "sold")
    end
  end

  # --- Step 4: Neighbourhood assignment ---

  defp assign_neighbourhoods do
    {:ok, count} = Listings.assign_all_neighbourhoods()
    Logger.info("ScrapeListings: Assigned neighbourhoods to #{count} listing(s)")
    count
  rescue
    e ->
      Logger.error("ScrapeListings: Neighbourhood assignment failed: #{inspect(e)}")
      0
  end

  # --- Logging ---

  defp log_summary(source_counts, merge_count, inserts, updates, failures, neighbourhood_count) do
    source_summary =
      source_counts
      |> Enum.map(fn {name, count} -> "#{name}: #{count}" end)
      |> Enum.join(", ")

    Logger.info("""
    ScrapeListings: Run complete
      Sources: #{source_summary}
      Merged (same MLS ID): #{merge_count}
      New inserts: #{inserts}
      Updates: #{updates}
      Failures: #{failures}
      Neighbourhoods assigned: #{neighbourhood_count}
    """)
  end
end
