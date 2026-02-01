defmodule CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers do
  @moduledoc """
  Oban worker that fetches and caches GeoJSON data from Calgary open data.

  Runs daily (configured in Oban cron) to keep geo layers up to date.
  """

  use Oban.Worker, queue: :geo_sync, max_attempts: 3

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Repo

  require Logger

  @layers [
    %{
      name: "Community Boundaries",
      source_url: "https://data.calgary.ca/resource/surr-xmvs.geojson?$limit=50000",
      layer_type: "polygon"
    },
    %{
      name: "Parks Pathways",
      source_url: "https://data.calgary.ca/resource/qndb-27qm.geojson?$limit=50000",
      layer_type: "line"
    },
    %{
      name: "Parks Trails",
      source_url: "https://data.calgary.ca/resource/tfmd-grpe.geojson?$limit=50000",
      layer_type: "line"
    }
  ]

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    sync_all()
  end

  @doc """
  Syncs all geo layers. Accepts optional keyword list for Req options (used in tests).
  """
  def sync_all(opts \\ []) do
    req_options = Keyword.get(opts, :req_options, [])
    Enum.each(@layers, &sync_layer(&1, req_options))
    cleanup_stale_layers()
    :ok
  end

  defp cleanup_stale_layers do
    expected_names = Enum.map(@layers, & &1.name)

    import Ecto.Query
    stale = from(l in Layer, where: l.name not in ^expected_names)

    {count, _} = Repo.delete_all(stale)

    if count > 0 do
      Logger.info("Removed #{count} stale geo layer(s)")
    end
  end

  defp sync_layer(%{name: name, source_url: url, layer_type: type}, req_options) do
    Logger.info("Syncing geo layer: #{name}")

    case Req.get(url, req_options) do
      {:ok, %{status: 200, body: body}} when is_map(body) ->
        now = DateTime.utc_now() |> DateTime.truncate(:second)

        attrs = %{
          name: name,
          source_url: url,
          layer_type: type,
          geojson: body,
          fetched_at: now
        }

        case Repo.get_by(Layer, name: name) do
          nil ->
            %Layer{}
            |> Layer.changeset(attrs)
            |> Repo.insert!()

          existing ->
            existing
            |> Layer.changeset(attrs)
            |> Repo.update!()
        end

        Logger.info("Synced geo layer: #{name}")

      {:ok, %{status: status}} ->
        Logger.error("Failed to fetch #{name}: HTTP #{status}")

      {:error, reason} ->
        Logger.error("Failed to fetch #{name}: #{inspect(reason)}")
    end
  end
end
