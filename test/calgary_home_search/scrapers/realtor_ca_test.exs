defmodule CalgaryHomeSearch.Scrapers.RealtorCaTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Scrapers.RealtorCa
  alias CalgaryHomeSearch.Listings

  @sample_listing %{
    "Id" => "12345",
    "MlsNumber" => "A2098765",
    "RelativeURLEn" => "/real-estate/12345/123-main-st-sw-calgary",
    "Property" => %{
      "Price" => "$450,000",
      "Address" => %{
        "AddressText" => "123 Main St SW, Calgary, AB",
        "Latitude" => "51.0447",
        "Longitude" => "-114.0719"
      }
    },
    "Building" => %{
      "Bedrooms" => "3",
      "BathroomTotal" => "2.5",
      "SizeInterior" => "1,500 sqft"
    }
  }

  @sample_listing_2 %{
    "Id" => "67890",
    "MlsNumber" => "A2098766",
    "RelativeURLEn" => "/real-estate/67890/456-centre-st-n-calgary",
    "Property" => %{
      "Price" => "$550,000",
      "Address" => %{
        "AddressText" => "456 Centre St N, Calgary, AB",
        "Latitude" => "51.06",
        "Longitude" => "-114.07"
      }
    },
    "Building" => %{
      "Bedrooms" => "4",
      "BathroomTotal" => "3",
      "SizeInterior" => "2,000 sqft"
    }
  }

  describe "parse_listing/1" do
    test "maps Realtor.ca JSON fields to listing params" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)

      assert params.address == "123 Main St SW, Calgary, AB"
      assert params.price == 450_000
      assert params.bedrooms == 3
      assert params.bathrooms == 2.5
      assert params.sqft == 1500
      assert params.lat == 51.0447
      assert params.lng == -114.0719

      assert params.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"

      assert params.listing_source == "realtor_ca"
      assert params.status == "active"
      assert params.mls_id == "A2098765"
    end

    test "handles missing optional fields gracefully" do
      raw = %{
        "Id" => "99999",
        "Property" => %{
          "Address" => %{
            "AddressText" => "789 Unknown Ave"
          }
        },
        "Building" => %{}
      }

      assert {:ok, params} = RealtorCa.parse_listing(raw)

      assert params.address == "789 Unknown Ave"
      assert params.price == nil
      assert params.bedrooms == nil
      assert params.bathrooms == nil
      assert params.sqft == nil
      assert params.lat == nil
      assert params.lng == nil
      assert params.listing_source == "realtor_ca"
    end

    test "handles completely empty raw data" do
      assert {:ok, params} = RealtorCa.parse_listing(%{})

      assert params.address == nil
      assert params.price == nil
      assert params.listing_url == nil
      assert params.listing_source == "realtor_ca"
    end

    test "parses integer price values" do
      raw = %{
        "Property" => %{
          "Price" => 500_000,
          "Address" => %{"AddressText" => "Test St"}
        },
        "Building" => %{}
      }

      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.price == 500_000
    end

    test "builds listing URL from RelativeURLEn" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)

      assert params.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"
    end

    test "falls back to Id for listing URL when no RelativeURLEn" do
      raw = %{"Id" => "12345", "Property" => %{}, "Building" => %{}}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.listing_url == "https://www.realtor.ca/real-estate/12345"
    end

    test "falls back to MlsNumber for listing URL" do
      raw = %{"MlsNumber" => "A2098765", "Property" => %{}, "Building" => %{}}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.listing_url == "https://www.realtor.ca/real-estate/A2098765"
    end

    test "builds address from components when AddressText is missing" do
      raw = %{
        "Property" => %{
          "Address" => %{
            "StreetAddress" => "123 Main St",
            "City" => "Calgary",
            "Province" => "Alberta"
          }
        },
        "Building" => %{}
      }

      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.address == "123 Main St, Calgary, Alberta"
    end
  end

  describe "fetch_listings/1" do
    test "fetches and paginates through all pages" do
      Req.Test.stub(RealtorCa, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        params = URI.decode_query(body)
        page = String.to_integer(params["CurrentPage"])

        response =
          case page do
            1 ->
              %{
                "Results" => [@sample_listing],
                "Paging" => %{
                  "CurrentPage" => 1,
                  "TotalPages" => 2,
                  "RecordsPerPage" => 50,
                  "TotalRecords" => 2
                }
              }

            2 ->
              %{
                "Results" => [@sample_listing_2],
                "Paging" => %{
                  "CurrentPage" => 2,
                  "TotalPages" => 2,
                  "RecordsPerPage" => 50,
                  "TotalRecords" => 2
                }
              }
          end

        Req.Test.json(conn, response)
      end)

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 req_options: [plug: {Req.Test, RealtorCa}],
                 rate_limit_ms: 0
               )

      assert length(results) == 2
      assert Enum.at(results, 0)["Id"] == "12345"
      assert Enum.at(results, 1)["Id"] == "67890"
    end

    test "handles single page of results" do
      Req.Test.stub(RealtorCa, fn conn ->
        response = %{
          "Results" => [@sample_listing],
          "Paging" => %{
            "CurrentPage" => 1,
            "TotalPages" => 1,
            "RecordsPerPage" => 50,
            "TotalRecords" => 1
          }
        }

        Req.Test.json(conn, response)
      end)

      assert {:ok, results} =
               RealtorCa.fetch_listings(req_options: [plug: {Req.Test, RealtorCa}])

      assert length(results) == 1
    end

    test "returns error on HTTP failure" do
      Req.Test.stub(RealtorCa, fn conn ->
        Plug.Conn.send_resp(conn, 500, "Internal Server Error")
      end)

      assert {:error, {:unexpected_status, 500}} =
               RealtorCa.fetch_listings(req_options: [plug: {Req.Test, RealtorCa}])
    end
  end

  describe "upsert logic" do
    test "upsert_listing/1 creates a new listing with mls_id" do
      {:ok, parsed} = RealtorCa.parse_listing(@sample_listing)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.address == "123 Main St SW, Calgary, AB"
      assert listing.price == 450_000
      assert listing.mls_id == "A2098765"

      assert listing.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"
    end

    test "upsert_listing/1 updates all data fields on duplicate mls_id" do
      {:ok, parsed} = RealtorCa.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 475_000, status: "sold"})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 475_000
      assert second.status == "sold"
      assert second.mls_id == "A2098765"

      # Verify only one record exists (deduped on mls_id)
      all_listings = Listings.list_listings()
      assert length(all_listings) == 1
    end

    test "upsert_listing/1 does not create duplicates on re-run (mls_id dedup)" do
      {:ok, parsed_1} = RealtorCa.parse_listing(@sample_listing)
      {:ok, parsed_2} = RealtorCa.parse_listing(@sample_listing_2)

      # First run
      assert {:ok, _} = Listings.upsert_listing(parsed_1)
      assert {:ok, _} = Listings.upsert_listing(parsed_2)
      assert length(Listings.list_listings()) == 2

      # Second run (simulating re-scrape) — same mls_ids, no duplicates
      assert {:ok, _} = Listings.upsert_listing(parsed_1)
      assert {:ok, _} = Listings.upsert_listing(parsed_2)
      assert length(Listings.list_listings()) == 2
    end
  end
end
