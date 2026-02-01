defmodule CalgaryHomeSearch.Scrapers.Workers.ScrapeListings do
  @moduledoc """
  Oban worker that runs scheduled scraping jobs across all configured scrapers.

  Runs every 6 hours by default (configured in Oban cron).
  """

  use Oban.Worker, queue: :scrapers, max_attempts: 3

  alias CalgaryHomeSearch.Listings

  require Logger

  @scrapers [
    CalgaryHomeSearch.Scrapers.RealtorCa,
    CalgaryHomeSearch.Scrapers.HouseSigma
  ]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    scrapers = Map.get(args, "scrapers", :all)

    active_scrapers =
      if scrapers == :all, do: @scrapers, else: filter_scrapers(scrapers)

    results =
      Enum.map(active_scrapers, fn scraper ->
        Logger.info("Running scraper: #{inspect(scraper)}")

        with {:ok, raw_listings} <- scraper.fetch_listings([]),
             parsed <- Enum.map(raw_listings, &scraper.parse_listing/1),
             ok_listings <- Enum.filter(parsed, &match?({:ok, _}, &1)) do
          upsert_results =
            Enum.map(ok_listings, fn {:ok, params} ->
              Listings.upsert_listing(params)
            end)

          succeeded = Enum.count(upsert_results, &match?({:ok, _}, &1))
          failed = length(upsert_results) - succeeded

          Logger.info(
            "Scraper #{inspect(scraper)}: #{succeeded} listings upserted, #{failed} failed"
          )

          {:ok, {scraper, succeeded}}
        else
          {:error, reason} ->
            Logger.error("Scraper #{inspect(scraper)} failed: #{inspect(reason)}")
            {:error, {scraper, reason}}
        end
      end)

    Logger.info("Scraping complete: #{inspect(results)}")
    :ok
  end

  defp filter_scrapers(names) when is_list(names) do
    name_set = MapSet.new(names)

    Enum.filter(@scrapers, fn scraper ->
      scraper |> Module.split() |> List.last() |> then(&MapSet.member?(name_set, &1))
    end)
  end
end
