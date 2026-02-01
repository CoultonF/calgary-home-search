defmodule CalgaryHomeSearch.Startup do
  @moduledoc """
  Boot-time data initialization.

  Checks if geo_layers and listings tables are empty and enqueues
  Oban jobs to populate them. This ensures data is available on
  first startup without waiting for the cron schedule.
  """

  use Task, restart: :temporary

  require Logger

  alias CalgaryHomeSearch.Repo
  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Listings.Listing
  alias CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers
  alias CalgaryHomeSearch.Scrapers.Workers.ScrapeListings

  def start_link(_arg) do
    Task.start_link(__MODULE__, :run, [])
  end

  def run do
    if Repo.aggregate(Layer, :count) == 0 do
      Logger.info("No geo layers found — enqueuing SyncGeoLayers job")
      %{} |> SyncGeoLayers.new() |> Oban.insert()
    end

    if Repo.aggregate(Listing, :count) == 0 do
      Logger.info("No listings found — enqueuing ScrapeListings job")
      %{} |> ScrapeListings.new() |> Oban.insert()
    end
  end
end
