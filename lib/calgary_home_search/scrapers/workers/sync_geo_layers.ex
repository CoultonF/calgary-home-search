defmodule CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers do
  @moduledoc """
  Oban worker that fetches and caches GeoJSON data from Calgary open data.

  Runs daily (configured in Oban cron) to keep geo layers up to date.
  """

  use Oban.Worker, queue: :geo_sync, max_attempts: 3

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Neighbourhoods
  alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood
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
    sync_neighbourhood_geometries()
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

  defp sync_neighbourhood_geometries do
    case Repo.get_by(Layer, name: "Community Boundaries") do
      nil ->
        Logger.warning(
          "Community Boundaries layer not found — skipping neighbourhood geometry sync"
        )

      %Layer{geojson: geojson} ->
        features = Map.get(geojson, "features", [])
        count = Enum.count(features, &sync_neighbourhood_geometry/1)
        Logger.info("Updated #{count} neighbourhood geometries from Community Boundaries")
    end
  end

  defp sync_neighbourhood_geometry(%{
         "properties" => %{"name" => name},
         "geometry" => geojson_geometry
       })
       when is_binary(name) and name != "" do
    case decode_as_multi_polygon(geojson_geometry) do
      {:ok, geometry} ->
        neighbourhood =
          Neighbourhoods.get_neighbourhood_by_name(name) ||
            %Neighbourhood{}

        changeset =
          Neighbourhood.changeset(neighbourhood, %{name: name, geometry: geometry})

        case Repo.insert_or_update(changeset) do
          {:ok, _} ->
            true

          {:error, changeset} ->
            Logger.warning("Failed to upsert neighbourhood #{name}: #{inspect(changeset.errors)}")
            false
        end

      {:error, reason} ->
        Logger.warning("Failed to decode geometry for neighbourhood #{name}: #{inspect(reason)}")
        false
    end
  end

  defp sync_neighbourhood_geometry(_feature), do: false

  defp decode_as_multi_polygon(geojson_geometry) do
    case Geo.JSON.decode(geojson_geometry) do
      {:ok, %Geo.Polygon{coordinates: coords, srid: srid}} ->
        {:ok, %Geo.MultiPolygon{coordinates: [coords], srid: srid || 4326}}

      {:ok, %Geo.MultiPolygon{} = multi} ->
        {:ok, %Geo.MultiPolygon{multi | srid: multi.srid || 4326}}

      {:ok, other} ->
        {:error, "Unexpected geometry type: #{inspect(other.__struct__)}"}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
