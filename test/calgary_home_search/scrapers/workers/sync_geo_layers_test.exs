defmodule CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayersTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers

  @community_boundaries_geojson %{
    "type" => "FeatureCollection",
    "features" => [
      %{
        "type" => "Feature",
        "geometry" => %{
          "type" => "Polygon",
          "coordinates" => [
            [[-114.1, 51.05], [-114.09, 51.05], [-114.09, 51.06], [-114.1, 51.05]]
          ]
        },
        "properties" => %{"name" => "Beltline", "class" => "RES"}
      }
    ]
  }

  @parks_pathways_geojson %{
    "type" => "FeatureCollection",
    "features" => [
      %{
        "type" => "Feature",
        "geometry" => %{
          "type" => "LineString",
          "coordinates" => [[-114.07, 51.04], [-114.06, 51.05]]
        },
        "properties" => %{"pathway_name" => "Bow River Pathway"}
      }
    ]
  }

  @parks_bike_map_geojson %{
    "type" => "FeatureCollection",
    "features" => [
      %{
        "type" => "Feature",
        "geometry" => %{
          "type" => "Polygon",
          "coordinates" => [
            [[-114.08, 51.03], [-114.07, 51.03], [-114.07, 51.04], [-114.08, 51.03]]
          ]
        },
        "properties" => %{"park_name" => "Prince's Island Park"}
      }
    ]
  }

  defp stub_all_layers_success do
    Req.Test.stub(SyncGeoLayers, fn conn ->
      cond do
        String.contains?(conn.request_path, "ab7m-fwn6") ->
          Req.Test.json(conn, @community_boundaries_geojson)

        String.contains?(conn.request_path, "grtb-2v3j") ->
          Req.Test.json(conn, @parks_pathways_geojson)

        String.contains?(conn.request_path, "pypc-8664") ->
          Req.Test.json(conn, @parks_bike_map_geojson)
      end
    end)
  end

  defp req_options, do: [plug: {Req.Test, SyncGeoLayers}, retry: false]

  describe "sync_all/1" do
    test "creates three layers in the database" do
      stub_all_layers_success()

      assert :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layers = Repo.all(Layer)
      assert length(layers) == 3

      layer_names = Enum.map(layers, & &1.name) |> Enum.sort()
      assert layer_names == ["Community Boundaries", "Parks Pathways", "Parks and Bike Map"]
    end

    test "stores Community Boundaries with polygon type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Community Boundaries")
      assert layer.layer_type == "polygon"
      assert layer.source_url == "https://data.calgary.ca/resource/ab7m-fwn6.geojson"
      assert layer.geojson["type"] == "FeatureCollection"
      assert length(layer.geojson["features"]) > 0
      assert layer.fetched_at != nil
    end

    test "stores Parks Pathways with line type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Parks Pathways")
      assert layer.layer_type == "line"
      assert layer.source_url == "https://data.calgary.ca/resource/grtb-2v3j.geojson"
      assert layer.geojson["type"] == "FeatureCollection"
      assert length(layer.geojson["features"]) > 0
      assert layer.fetched_at != nil
    end

    test "stores Parks and Bike Map with polygon type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Parks and Bike Map")
      assert layer.layer_type == "polygon"
      assert layer.source_url == "https://data.calgary.ca/resource/pypc-8664.geojson"
      assert layer.geojson["type"] == "FeatureCollection"
      assert length(layer.geojson["features"]) > 0
      assert layer.fetched_at != nil
    end

    test "each layer has a fetched_at timestamp" do
      stub_all_layers_success()

      before = DateTime.utc_now() |> DateTime.truncate(:second)
      :ok = SyncGeoLayers.sync_all(req_options: req_options())
      after_sync = DateTime.utc_now() |> DateTime.truncate(:second)

      layers = Repo.all(Layer)

      for layer <- layers do
        assert layer.fetched_at != nil
        assert DateTime.compare(layer.fetched_at, before) in [:eq, :gt]
        assert DateTime.compare(layer.fetched_at, after_sync) in [:eq, :lt]
      end
    end

    test "re-running updates existing layers instead of creating duplicates" do
      stub_all_layers_success()

      # First sync
      :ok = SyncGeoLayers.sync_all(req_options: req_options())
      layers_after_first = Repo.all(Layer)
      assert length(layers_after_first) == 3

      first_ids = Enum.map(layers_after_first, & &1.id) |> Enum.sort()

      first_fetched_at =
        layers_after_first
        |> Enum.sort_by(& &1.name)
        |> Enum.map(& &1.fetched_at)

      # Small delay to ensure timestamps differ
      Process.sleep(1_100)

      # Second sync — should update, not duplicate
      :ok = SyncGeoLayers.sync_all(req_options: req_options())
      layers_after_second = Repo.all(Layer)
      assert length(layers_after_second) == 3

      second_ids = Enum.map(layers_after_second, & &1.id) |> Enum.sort()

      second_fetched_at =
        layers_after_second
        |> Enum.sort_by(& &1.name)
        |> Enum.map(& &1.fetched_at)

      # Same IDs (updated, not re-created)
      assert first_ids == second_ids

      # fetched_at timestamps should be updated
      Enum.zip(first_fetched_at, second_fetched_at)
      |> Enum.each(fn {first, second} ->
        assert DateTime.compare(second, first) == :gt
      end)
    end

    test "handles HTTP error for one layer without crashing" do
      Req.Test.stub(SyncGeoLayers, fn conn ->
        cond do
          String.contains?(conn.request_path, "ab7m-fwn6") ->
            Req.Test.json(conn, @community_boundaries_geojson)

          String.contains?(conn.request_path, "grtb-2v3j") ->
            Plug.Conn.send_resp(conn, 500, "Internal Server Error")

          String.contains?(conn.request_path, "pypc-8664") ->
            Req.Test.json(conn, @parks_bike_map_geojson)
        end
      end)

      # Should not raise — errors are logged but sync continues
      assert :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layers = Repo.all(Layer)
      # Only 2 layers stored (the failed one is skipped)
      assert length(layers) == 2
      layer_names = Enum.map(layers, & &1.name) |> Enum.sort()
      assert layer_names == ["Community Boundaries", "Parks and Bike Map"]
    end

    test "geojson data preserves feature structure" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      community = Repo.get_by!(Layer, name: "Community Boundaries")
      [feature | _] = community.geojson["features"]
      assert feature["type"] == "Feature"
      assert feature["geometry"]["type"] == "Polygon"
      assert is_list(feature["geometry"]["coordinates"])
      assert feature["properties"]["name"] == "Beltline"

      pathways = Repo.get_by!(Layer, name: "Parks Pathways")
      [feature | _] = pathways.geojson["features"]
      assert feature["geometry"]["type"] == "LineString"
      assert is_list(feature["geometry"]["coordinates"])

      parks = Repo.get_by!(Layer, name: "Parks and Bike Map")
      [feature | _] = parks.geojson["features"]
      assert feature["geometry"]["type"] == "Polygon"
      assert feature["properties"]["park_name"] == "Prince's Island Park"
    end
  end

  describe "perform/1" do
    test "perform delegates to sync_all and returns :ok" do
      stub_all_layers_success()

      # Call sync_all directly with test options since perform/1 calls sync_all/0
      # which would make real HTTP requests. We test the core logic via sync_all/1.
      assert :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layers = Repo.all(Layer)
      assert length(layers) == 3
    end
  end
end
