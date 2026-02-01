defmodule CalgaryHomeSearch.Scrapers.HouseSigmaTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Scrapers.HouseSigma
  alias CalgaryHomeSearch.Listings

  @sample_listing %{
    "id_listing" => "abc123",
    "mls" => "A2099001",
    "address" => "100 Stephen Ave SW",
    "city" => "Calgary",
    "province" => "AB",
    "sold_price" => "$650,000",
    "list_price" => "$680,000",
    "bedroom" => "3",
    "bathroom" => "2.5",
    "house_area" => "1800 sqft",
    "lat" => "51.0453",
    "lng" => "-114.0625"
  }

  @sample_listing_2 %{
    "id_listing" => "def456",
    "mls" => "A2099002",
    "address" => "200 4th Ave SW",
    "city" => "Calgary",
    "province" => "AB",
    "sold_price" => 520_000,
    "list_price" => 540_000,
    "bedroom" => 4,
    "bathroom" => 3.0,
    "house_area" => 2200,
    "lat" => 51.0512,
    "lng" => -114.0734
  }

  @valid_config [email: "test@example.com", password: "secret123"]

  # Stub helper that routes responses by request path.
  # Accepts keyword options to customise individual endpoint behaviours.
  defp stub_api(opts \\ []) do
    access_token_resp = Keyword.get(opts, :access_token, :success)
    signin_resp = Keyword.get(opts, :signin, :success)
    listing_resp = Keyword.get(opts, :listing, :empty)

    Req.Test.stub(HouseSigma, fn conn ->
      case conn.request_path do
        "/bkv2/api/init/accesstoken/new" ->
          handle_access_token(conn, access_token_resp)

        "/bkv2/api/init/app" ->
          Req.Test.json(conn, %{"status" => true, "data" => %{}})

        "/bkv2/api/auth/user/signin" ->
          handle_signin(conn, signin_resp)

        "/bkv2/api/search/mapsearchv3/listing" ->
          handle_listing_search(conn, listing_resp)

        _ ->
          Plug.Conn.send_resp(conn, 404, "Not Found")
      end
    end)
  end

  defp handle_access_token(conn, :success) do
    Req.Test.json(conn, %{
      "status" => true,
      "data" => %{"access_token" => "test_access_token_xyz"}
    })
  end

  defp handle_access_token(conn, :missing_token) do
    Req.Test.json(conn, %{"status" => true, "data" => %{}})
  end

  defp handle_access_token(conn, :api_error) do
    Req.Test.json(conn, %{
      "status" => false,
      "error" => %{"code" => 1001, "message" => "Token generation failed"}
    })
  end

  defp handle_access_token(conn, {:http_error, status}) do
    Plug.Conn.send_resp(conn, status, "Error")
  end

  defp handle_signin(conn, :success) do
    Req.Test.json(conn, %{
      "status" => true,
      "data" => %{"user_id" => "u123", "name" => "Test User"}
    })
  end

  defp handle_signin(conn, :wrong_password) do
    Req.Test.json(conn, %{
      "status" => false,
      "error" => %{"code" => 2001, "message" => "Wrong password"}
    })
  end

  defp handle_signin(conn, {:http_error, status}) do
    Plug.Conn.send_resp(conn, status, "Error")
  end

  defp handle_listing_search(conn, :empty) do
    Req.Test.json(conn, %{"status" => true, "data" => %{"list" => []}})
  end

  defp handle_listing_search(conn, {:clusters, clusters}) do
    Req.Test.json(conn, %{"status" => true, "data" => %{"list" => clusters}})
  end

  defp handle_listing_search(conn, :api_error) do
    Req.Test.json(conn, %{
      "status" => false,
      "error" => %{"code" => 4001, "message" => "Search failed"}
    })
  end

  defp handle_listing_search(conn, {:http_error, status}) do
    Plug.Conn.send_resp(conn, status, "Error")
  end

  # -------------------------------------------------------------------
  # parse_listing/1
  # -------------------------------------------------------------------

  describe "parse_listing/1" do
    test "maps HouseSigma JSON fields to listing params with default active status" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.address == "100 Stephen Ave SW, Calgary, AB"
      assert params.price == 680_000
      assert params.bedrooms == 3
      assert params.bathrooms == 2.5
      assert params.sqft == 1800
      assert params.lat == 51.0453
      assert params.lng == -114.0625

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=abc123"

      assert params.listing_source == "house_sigma"
      assert params.status == "active"
      assert params.mls_id == "A2099001"
    end

    test "uses sold_price when _status is sold" do
      raw = Map.put(@sample_listing, "_status", "sold")
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_000
      assert params.status == "sold"
    end

    test "uses list_price when _status is active" do
      raw = Map.put(@sample_listing, "_status", "active")
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 680_000
      assert params.status == "active"
    end

    test "handles numeric (non-string) values" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing_2)

      assert params.address == "200 4th Ave SW, Calgary, AB"
      assert params.price == 540_000
      assert params.bedrooms == 4
      assert params.bathrooms == 3.0
      assert params.sqft == 2200
      assert params.lat == 51.0512
      assert params.lng == -114.0734
    end

    test "falls back to sold_price when list_price is nil for active status" do
      raw = %{@sample_listing | "list_price" => nil}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_000
    end

    test "falls back to list_price when sold_price is nil for sold status" do
      raw = @sample_listing |> Map.put("_status", "sold") |> Map.put("sold_price", nil)
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 680_000
    end

    test "handles missing optional fields gracefully" do
      raw = %{
        "address" => "789 Unknown Ave",
        "city" => "Calgary",
        "province" => "AB"
      }

      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.address == "789 Unknown Ave, Calgary, AB"
      assert params.price == nil
      assert params.bedrooms == nil
      assert params.bathrooms == nil
      assert params.sqft == nil
      assert params.lat == nil
      assert params.lng == nil
      assert params.listing_url == nil
      assert params.listing_source == "house_sigma"
    end

    test "handles completely empty raw data" do
      assert {:ok, params} = HouseSigma.parse_listing(%{})

      assert params.address == nil
      assert params.price == nil
      assert params.listing_url == nil
      assert params.listing_source == "house_sigma"
    end

    test "builds listing URL from id_listing" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=abc123"
    end

    test "falls back to mls for listing URL when no id_listing" do
      raw = Map.delete(@sample_listing, "id_listing")
      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=A2099001"
    end

    test "falls back to address_full when address components are missing" do
      raw = %{"address_full" => "100 Stephen Ave SW, Calgary, AB T2P 1J4"}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.address == "100 Stephen Ave SW, Calgary, AB T2P 1J4"
    end

    test "handles float price values" do
      raw = %{@sample_listing | "list_price" => 650_000.50}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_001
    end
  end

  # -------------------------------------------------------------------
  # login/1
  # -------------------------------------------------------------------

  describe "login/1" do
    test "successful login with credentials returns session with access_token and user" do
      stub_api(signin: :success)

      assert {:ok, session} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )

      assert session.access_token == "test_access_token_xyz"
      assert is_map(session.user)
    end

    test "login without credentials returns session with access_token only" do
      stub_api()

      assert {:ok, session} =
               HouseSigma.login(
                 config: [email: nil, password: nil],
                 req_options: [plug: {Req.Test, HouseSigma}]
               )

      assert session.access_token == "test_access_token_xyz"
      refute Map.has_key?(session, :user)
    end

    test "login with empty credentials returns session with access_token only" do
      stub_api()

      assert {:ok, session} =
               HouseSigma.login(
                 config: [email: "", password: ""],
                 req_options: [plug: {Req.Test, HouseSigma}]
               )

      assert session.access_token == "test_access_token_xyz"
      refute Map.has_key?(session, :user)
    end

    test "login falls back to access_token when signin fails" do
      stub_api(signin: :wrong_password)

      assert {:ok, session} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )

      assert session.access_token == "test_access_token_xyz"
      refute Map.has_key?(session, :user)
    end

    test "login returns error when access token response is missing token" do
      stub_api(access_token: :missing_token)

      assert {:error, :no_access_token} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end

    test "login returns error when access token API fails" do
      stub_api(access_token: :api_error)

      assert {:error, {:access_token_failed, _}} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end

    test "login returns error when access token HTTP request fails" do
      stub_api(access_token: {:http_error, 500})

      assert {:error, {:unexpected_status, 500}} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end
  end

  # -------------------------------------------------------------------
  # session_headers/1
  # -------------------------------------------------------------------

  describe "session_headers/1" do
    test "builds headers with Bearer auth for valid session" do
      session = %{access_token: "my_token"}
      headers = HouseSigma.session_headers(session)

      assert {"authorization", "Bearer my_token"} in headers
      assert {"user-agent", _} = List.keyfind(headers, "user-agent", 0)
      assert {"HS-Client-Type", "desktop_v7"} in headers
    end

    test "returns base headers for non-session map" do
      headers = HouseSigma.session_headers(%{})

      assert {"user-agent", _} = List.keyfind(headers, "user-agent", 0)
      assert {"HS-Client-Type", "desktop_v7"} in headers
      refute List.keyfind(headers, "authorization", 0)
    end
  end

  # -------------------------------------------------------------------
  # fetch_listings/1
  # -------------------------------------------------------------------

  describe "fetch_listings/1" do
    test "returns empty list when no clusters found" do
      stub_api(listing: :empty)

      assert {:ok, []} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )
    end

    test "fetches listing clusters and returns stubs with cluster coordinates" do
      clusters = [
        %{
          "count" => 2,
          "ids" => ["id1", "id2"],
          "location" => %{"lat" => 51.04, "lon" => -114.07}
        }
      ]

      stub_api(listing: {:clusters, clusters})

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )

      assert length(results) == 2
      assert Enum.all?(results, &(&1["_status"] == "active"))
      assert Enum.map(results, & &1["id_listing"]) |> Enum.sort() == ["id1", "id2"]

      # Stubs inherit approximate coordinates from the cluster location
      assert Enum.all?(results, &(&1["lat"] == 51.04))
      assert Enum.all?(results, &(&1["lng"] == -114.07))
    end

    test "handles multiple clusters with multiple IDs" do
      clusters = [
        %{
          "count" => 2,
          "ids" => ["id1", "id2"],
          "location" => %{"lat" => 51.04, "lon" => -114.07}
        },
        %{"count" => 1, "ids" => ["id3"], "location" => %{"lat" => 51.05, "lon" => -114.08}}
      ]

      stub_api(listing: {:clusters, clusters})

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )

      assert length(results) == 3
      ids = Enum.map(results, & &1["id_listing"]) |> Enum.sort()
      assert ids == ["id1", "id2", "id3"]

      # Each stub gets coordinates from its own cluster
      coords = Map.new(results, fn r -> {r["id_listing"], {r["lat"], r["lng"]}} end)
      assert coords["id1"] == {51.04, -114.07}
      assert coords["id2"] == {51.04, -114.07}
      assert coords["id3"] == {51.05, -114.08}
    end

    test "returns error when listing search returns API error" do
      stub_api(listing: :api_error)

      assert {:error, {:api_error, 4001, "Search failed"}} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )
    end

    test "returns error when access token fails" do
      stub_api(access_token: :api_error)

      assert {:error, _} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )
    end

    test "returns error when listing HTTP request fails" do
      stub_api(listing: {:http_error, 500})

      assert {:error, {:unexpected_status, 500}} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )
    end
  end

  # -------------------------------------------------------------------
  # upsert integration
  # -------------------------------------------------------------------

  describe "upsert logic" do
    test "parsed HouseSigma listing can be upserted with mls_id" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.address == "100 Stephen Ave SW, Calgary, AB"
      assert listing.price == 680_000
      assert listing.listing_source == "house_sigma"
      assert listing.mls_id == "A2099001"
    end

    test "upsert updates all data fields on duplicate mls_id" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 640_000, status: "sold"})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 640_000
      assert second.status == "sold"
      assert second.mls_id == "A2099001"

      # Deduped on mls_id — only one record
      assert length(Listings.list_listings()) == 1
    end

    test "upsert merges data when same mls_id comes from different listing_source" do
      # First insert from house_sigma
      {:ok, parsed_hs} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, first} = Listings.upsert_listing(parsed_hs)

      assert first.listing_source == "house_sigma"
      assert first.mls_id == "A2099001"

      # Second insert from realtor_ca with same mls_id but different source/data
      realtor_params = %{
        address: "100 Stephen Avenue SW, Calgary, AB",
        price: 690_000,
        bedrooms: 3,
        bathrooms: 2.5,
        sqft: 1900,
        listing_url: "https://www.realtor.ca/real-estate/12345/100-stephen-ave-sw",
        listing_source: "realtor_ca",
        status: "active",
        lat: 51.0454,
        lng: -114.0626,
        mls_id: "A2099001",
        property_type: "Single Family",
        year_built: 2005
      }

      assert {:ok, second} = Listings.upsert_listing(realtor_params)

      # Should merge into the same record — all fields replaced
      assert second.mls_id == "A2099001"
      assert second.listing_source == "realtor_ca"
      assert second.price == 690_000
      assert second.sqft == 1900
      assert second.property_type == "Single Family"
      assert second.year_built == 2005
      assert second.listing_url == "https://www.realtor.ca/real-estate/12345/100-stephen-ave-sw"

      # Only one record in the DB
      assert length(Listings.list_listings()) == 1
    end
  end
end
