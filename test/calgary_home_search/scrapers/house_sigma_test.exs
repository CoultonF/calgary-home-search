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

  describe "parse_listing/1" do
    test "maps HouseSigma JSON fields to listing params" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.address == "100 Stephen Ave SW, Calgary, AB"
      assert params.price == 650_000
      assert params.bedrooms == 3
      assert params.bathrooms == 2.5
      assert params.sqft == 1800
      assert params.lat == 51.0453
      assert params.lng == -114.0625

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=abc123"

      assert params.listing_source == "house_sigma"
      assert params.status == "active"
    end

    test "handles numeric (non-string) values" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing_2)

      assert params.address == "200 4th Ave SW, Calgary, AB"
      assert params.price == 520_000
      assert params.bedrooms == 4
      assert params.bathrooms == 3.0
      assert params.sqft == 2200
      assert params.lat == 51.0512
      assert params.lng == -114.0734
    end

    test "falls back to list_price when sold_price is nil" do
      raw = %{@sample_listing | "sold_price" => nil}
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
      raw = %{@sample_listing | "sold_price" => 650_000.50}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_001
    end
  end

  describe "login/1" do
    test "successful login returns session with token and cookies" do
      Req.Test.stub(HouseSigma, fn conn ->
        conn
        |> Plug.Conn.put_resp_header("set-cookie", "session_id=abc123; Path=/; HttpOnly")
        |> Req.Test.json(%{
          "err_code" => 0,
          "data" => %{"token" => "test_token_xyz"}
        })
      end)

      assert {:ok, session} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )

      assert session.token == "test_token_xyz"
      assert is_binary(session.cookies)
    end

    test "login with error code returns error" do
      Req.Test.stub(HouseSigma, fn conn ->
        Req.Test.json(conn, %{
          "err_code" => 1001,
          "err_msg" => "Invalid credentials",
          "data" => %{}
        })
      end)

      assert {:error, {:login_error, "Invalid credentials"}} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end

    test "login with HTTP failure returns error" do
      Req.Test.stub(HouseSigma, fn conn ->
        Plug.Conn.send_resp(conn, 500, "Internal Server Error")
      end)

      assert {:error, {:login_failed, 500}} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end

    test "login with unexpected response format returns error" do
      Req.Test.stub(HouseSigma, fn conn ->
        Req.Test.json(conn, %{"unexpected" => "format"})
      end)

      assert {:error, :unexpected_response} =
               HouseSigma.login(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}]
               )
    end

    test "missing email returns no_credentials error" do
      assert {:error, :no_credentials} =
               HouseSigma.login(config: [email: nil, password: "secret123"])
    end

    test "empty email returns no_credentials error" do
      assert {:error, :no_credentials} =
               HouseSigma.login(config: [email: "", password: "secret123"])
    end

    test "missing password returns no_credentials error" do
      assert {:error, :no_credentials} =
               HouseSigma.login(config: [email: "test@example.com", password: nil])
    end

    test "empty password returns no_credentials error" do
      assert {:error, :no_credentials} =
               HouseSigma.login(config: [email: "test@example.com", password: ""])
    end
  end

  describe "fetch_listings/1" do
    test "fetches and paginates through all pages" do
      # Use a counter to track which request is being made (login vs page 1 vs page 2)
      counter = :counters.new(1, [:atomics])

      Req.Test.stub(HouseSigma, fn conn ->
        :counters.add(counter, 1, 1)
        request_num = :counters.get(counter, 1)

        {:ok, body, conn} = Plug.Conn.read_body(conn)
        params = Jason.decode!(body)

        case request_num do
          # First request is login
          1 ->
            conn
            |> Plug.Conn.put_resp_header("set-cookie", "sid=test; Path=/")
            |> Req.Test.json(%{
              "err_code" => 0,
              "data" => %{"token" => "test_token"}
            })

          # Second request is page 1 of listings
          2 ->
            assert params["page_num"] == 1

            Req.Test.json(conn, %{
              "data" => %{
                "list" => [@sample_listing],
                "total_count" => 100
              }
            })

          # Third request is page 2 of listings
          3 ->
            assert params["page_num"] == 2

            Req.Test.json(conn, %{
              "data" => %{
                "list" => [@sample_listing_2],
                "total_count" => 100
              }
            })
        end
      end)

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )

      assert length(results) == 2
      assert Enum.at(results, 0)["id_listing"] == "abc123"
      assert Enum.at(results, 1)["id_listing"] == "def456"
    end

    test "handles single page of results" do
      counter = :counters.new(1, [:atomics])

      Req.Test.stub(HouseSigma, fn conn ->
        :counters.add(counter, 1, 1)
        request_num = :counters.get(counter, 1)

        case request_num do
          1 ->
            conn
            |> Plug.Conn.put_resp_header("set-cookie", "sid=test; Path=/")
            |> Req.Test.json(%{
              "err_code" => 0,
              "data" => %{"token" => "test_token"}
            })

          2 ->
            Req.Test.json(conn, %{
              "data" => %{
                "list" => [@sample_listing],
                "total_count" => 1
              }
            })
        end
      end)

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )

      assert length(results) == 1
    end

    test "returns error when login fails" do
      Req.Test.stub(HouseSigma, fn conn ->
        Req.Test.json(conn, %{
          "err_code" => 1001,
          "err_msg" => "Invalid credentials",
          "data" => %{}
        })
      end)

      assert {:error, {:login_error, "Invalid credentials"}} =
               HouseSigma.fetch_listings(
                 config: @valid_config,
                 req_options: [plug: {Req.Test, HouseSigma}],
                 rate_limit_ms: 0
               )
    end

    test "returns error when credentials are missing" do
      assert {:error, :no_credentials} =
               HouseSigma.fetch_listings(config: [email: nil, password: nil])
    end
  end

  describe "session_headers/1" do
    test "builds headers with token and cookies" do
      session = %{token: "my_token", cookies: "sid=abc; uid=xyz"}
      headers = HouseSigma.session_headers(session)

      assert {"authorization", "Bearer my_token"} in headers
      assert {"cookie", "sid=abc; uid=xyz"} in headers
      assert {"user-agent", _} = List.keyfind(headers, "user-agent", 0)
    end

    test "omits cookie header when cookies are empty" do
      session = %{token: "my_token", cookies: ""}
      headers = HouseSigma.session_headers(session)

      assert {"authorization", "Bearer my_token"} in headers
      refute List.keyfind(headers, "cookie", 0)
    end

    test "omits authorization header when token is nil" do
      session = %{token: nil, cookies: "sid=abc"}
      headers = HouseSigma.session_headers(session)

      assert {"cookie", "sid=abc"} in headers
      refute List.keyfind(headers, "authorization", 0)
    end

    test "returns minimal headers for non-session map" do
      headers = HouseSigma.session_headers(%{})
      assert {"user-agent", _} = List.keyfind(headers, "user-agent", 0)
    end
  end

  describe "upsert logic" do
    test "parsed HouseSigma listing can be upserted" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.address == "100 Stephen Ave SW, Calgary, AB"
      assert listing.price == 650_000
      assert listing.listing_source == "house_sigma"
    end

    test "upsert updates price and status on duplicate listing_url" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 640_000, status: "sold"})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 640_000
      assert second.status == "sold"

      assert length(Listings.list_listings()) == 1
    end
  end
end
