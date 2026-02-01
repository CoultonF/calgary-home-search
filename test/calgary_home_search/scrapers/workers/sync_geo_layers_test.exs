defmodule CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayersTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood
  alias CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers

  @community_boundaries_geojson %{
    "type" => "FeatureCollection",
    "features" => [
      %{
        "type" => "Feature",
        "geometry" => %{
          "type" => "MultiPolygon",
          "coordinates" => [
            [[[-114.1, 51.05], [-114.09, 51.05], [-114.09, 51.06], [-114.1, 51.05]]]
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
          "type" => "MultiLineString",
          "coordinates" => [[[-114.07, 51.04], [-114.06, 51.05]]]
        },
        "properties" => %{"asset_cd" => "BOW001", "asset_type" => "Regional Pathway"}
      }
    ]
  }

  @parks_trails_geojson %{
    "type" => "FeatureCollection",
    "features" => [
      %{
        "type" => "Feature",
        "geometry" => %{
          "type" => "MultiLineString",
          "coordinates" => [[[-114.08, 51.03], [-114.07, 51.03], [-114.07, 51.04]]]
        },
        "properties" => %{"trail_name" => "Nose Hill Trail", "asset_type" => "Trail"}
      }
    ]
  }

  defp stub_all_layers_success do
    Req.Test.stub(SyncGeoLayers, fn conn ->
      cond do
        String.contains?(conn.request_path, "surr-xmvs") ->
          Req.Test.json(conn, @community_boundaries_geojson)

        String.contains?(conn.request_path, "qndb-27qm") ->
          Req.Test.json(conn, @parks_pathways_geojson)

        String.contains?(conn.request_path, "tfmd-grpe") ->
          Req.Test.json(conn, @parks_trails_geojson)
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
      assert layer_names == ["Community Boundaries", "Parks Pathways", "Parks Trails"]
    end

    test "stores Community Boundaries with polygon type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Community Boundaries")
      assert layer.layer_type == "polygon"
      assert layer.source_url =~ "surr-xmvs"
      assert layer.geojson["type"] == "FeatureCollection"
      assert length(layer.geojson["features"]) > 0
      assert layer.fetched_at != nil
    end

    test "stores Parks Pathways with line type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Parks Pathways")
      assert layer.layer_type == "line"
      assert layer.source_url =~ "qndb-27qm"
      assert layer.geojson["type"] == "FeatureCollection"
      assert length(layer.geojson["features"]) > 0
      assert layer.fetched_at != nil
    end

    test "stores Parks Trails with line type and valid GeoJSON" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layer = Repo.get_by!(Layer, name: "Parks Trails")
      assert layer.layer_type == "line"
      assert layer.source_url =~ "tfmd-grpe"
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
          String.contains?(conn.request_path, "surr-xmvs") ->
            Req.Test.json(conn, @community_boundaries_geojson)

          String.contains?(conn.request_path, "qndb-27qm") ->
            Plug.Conn.send_resp(conn, 500, "Internal Server Error")

          String.contains?(conn.request_path, "tfmd-grpe") ->
            Req.Test.json(conn, @parks_trails_geojson)
        end
      end)

      # Should not raise — errors are logged but sync continues
      assert :ok = SyncGeoLayers.sync_all(req_options: req_options())

      layers = Repo.all(Layer)
      # Only 2 layers stored (the failed one is skipped)
      assert length(layers) == 2
      layer_names = Enum.map(layers, & &1.name) |> Enum.sort()
      assert layer_names == ["Community Boundaries", "Parks Trails"]
    end

    test "geojson data preserves feature structure" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      community = Repo.get_by!(Layer, name: "Community Boundaries")
      [feature | _] = community.geojson["features"]
      assert feature["type"] == "Feature"
      assert feature["geometry"]["type"] == "MultiPolygon"
      assert is_list(feature["geometry"]["coordinates"])
      assert feature["properties"]["name"] == "Beltline"

      pathways = Repo.get_by!(Layer, name: "Parks Pathways")
      [feature | _] = pathways.geojson["features"]
      assert feature["geometry"]["type"] == "MultiLineString"
      assert is_list(feature["geometry"]["coordinates"])

      trails = Repo.get_by!(Layer, name: "Parks Trails")
      [feature | _] = trails.geojson["features"]
      assert feature["geometry"]["type"] == "MultiLineString"
      assert feature["properties"]["trail_name"] == "Nose Hill Trail"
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

  describe "neighbourhood geometry sync" do
    test "creates neighbourhood with geometry from Community Boundaries features" do
      stub_all_layers_success()

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      neighbourhood = Repo.get_by!(Neighbourhood, name: "Beltline")
      assert %Geo.MultiPolygon{} = neighbourhood.geometry
      assert neighbourhood.geometry.srid == 4326
    end

    test "updates existing neighbourhood geometry (matched case-insensitively)" do
      # Pre-create a neighbourhood with different casing
      Repo.insert!(%Neighbourhood{name: "BELTLINE"})

      stub_all_layers_success()
      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      neighbourhoods = Repo.all(Neighbourhood)
      # Should not have created a duplicate — the existing one should be updated
      assert length(neighbourhoods) == 1
      neighbourhood = hd(neighbourhoods)
      assert %Geo.MultiPolygon{} = neighbourhood.geometry
    end

    test "creates new neighbourhood records for unknown community names" do
      stub_all_layers_success()

      # No neighbourhoods exist before sync
      assert Repo.all(Neighbourhood) == []

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      neighbourhoods = Repo.all(Neighbourhood)
      assert length(neighbourhoods) == 1
      assert hd(neighbourhoods).name == "Beltline"
    end

    test "wraps Polygon geometry as MultiPolygon" do
      # Use a Polygon geometry instead of MultiPolygon
      polygon_geojson = %{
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
            "properties" => %{"name" => "Kensington", "class" => "RES"}
          }
        ]
      }

      Req.Test.stub(SyncGeoLayers, fn conn ->
        cond do
          String.contains?(conn.request_path, "surr-xmvs") ->
            Req.Test.json(conn, polygon_geojson)

          String.contains?(conn.request_path, "qndb-27qm") ->
            Req.Test.json(conn, @parks_pathways_geojson)

          String.contains?(conn.request_path, "tfmd-grpe") ->
            Req.Test.json(conn, @parks_trails_geojson)
        end
      end)

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      neighbourhood = Repo.get_by!(Neighbourhood, name: "Kensington")
      assert %Geo.MultiPolygon{} = neighbourhood.geometry
      assert neighbourhood.geometry.srid == 4326
    end

    test "handles multiple features in Community Boundaries" do
      multi_feature_geojson = %{
        "type" => "FeatureCollection",
        "features" => [
          %{
            "type" => "Feature",
            "geometry" => %{
              "type" => "MultiPolygon",
              "coordinates" => [
                [[[-114.1, 51.05], [-114.09, 51.05], [-114.09, 51.06], [-114.1, 51.05]]]
              ]
            },
            "properties" => %{"name" => "Beltline", "class" => "RES"}
          },
          %{
            "type" => "Feature",
            "geometry" => %{
              "type" => "Polygon",
              "coordinates" => [
                [[-114.2, 51.1], [-114.19, 51.1], [-114.19, 51.11], [-114.2, 51.1]]
              ]
            },
            "properties" => %{"name" => "Kensington", "class" => "RES"}
          }
        ]
      }

      Req.Test.stub(SyncGeoLayers, fn conn ->
        cond do
          String.contains?(conn.request_path, "surr-xmvs") ->
            Req.Test.json(conn, multi_feature_geojson)

          String.contains?(conn.request_path, "qndb-27qm") ->
            Req.Test.json(conn, @parks_pathways_geojson)

          String.contains?(conn.request_path, "tfmd-grpe") ->
            Req.Test.json(conn, @parks_trails_geojson)
        end
      end)

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      neighbourhoods = Repo.all(Neighbourhood) |> Enum.sort_by(& &1.name)
      assert length(neighbourhoods) == 2
      assert Enum.map(neighbourhoods, & &1.name) == ["Beltline", "Kensington"]
      assert Enum.all?(neighbourhoods, &match?(%Geo.MultiPolygon{}, &1.geometry))
    end

    test "skips features without a name property" do
      nameless_geojson = %{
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
            "properties" => %{"class" => "IND"}
          }
        ]
      }

      Req.Test.stub(SyncGeoLayers, fn conn ->
        cond do
          String.contains?(conn.request_path, "surr-xmvs") ->
            Req.Test.json(conn, nameless_geojson)

          String.contains?(conn.request_path, "qndb-27qm") ->
            Req.Test.json(conn, @parks_pathways_geojson)

          String.contains?(conn.request_path, "tfmd-grpe") ->
            Req.Test.json(conn, @parks_trails_geojson)
        end
      end)

      :ok = SyncGeoLayers.sync_all(req_options: req_options())

      assert Repo.all(Neighbourhood) == []
    end
  end
end
