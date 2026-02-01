defmodule CalgaryHomeSearch.Scrapers.Workers.ScrapeListingsTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Listings.PriceHistory
  alias CalgaryHomeSearch.Scrapers.Workers.ScrapeListings

  import CalgaryHomeSearch.ListingsFixtures

  # --- Mock scraper modules for testing ---

  defmodule MockRealtorCa do
    @behaviour CalgaryHomeSearch.Scrapers.Scraper

    @impl true
    def fetch_listings(_opts) do
      listings = Process.get(:mock_realtor_listings, [])
      Process.get(:mock_realtor_error) || {:ok, listings}
    end

    @impl true
    def parse_listing(raw), do: {:ok, raw}
  end

  defmodule MockHouseSigma do
    @behaviour CalgaryHomeSearch.Scrapers.Scraper

    @impl true
    def fetch_listings(_opts) do
      listings = Process.get(:mock_house_sigma_listings, [])
      Process.get(:mock_house_sigma_error) || {:ok, listings}
    end

    @impl true
    def parse_listing(raw), do: {:ok, raw}
  end

  defmodule FailingScraper do
    @behaviour CalgaryHomeSearch.Scrapers.Scraper

    @impl true
    def fetch_listings(_opts), do: {:error, :scraper_crashed}

    @impl true
    def parse_listing(raw), do: {:ok, raw}
  end

  # Helper to generate unique listing URLs
  defp unique_url, do: "https://example.com/listing/#{System.unique_integer([:positive])}"

  # --- merge_by_mls_id/1 tests ---

  describe "merge_by_mls_id/1" do
    test "single source listings pass through unchanged" do
      listings = [
        %{mls_id: "A1111", address: "123 Main St", listing_source: "realtor_ca", price: 800_000},
        %{mls_id: "A2222", address: "456 Oak Ave", listing_source: "realtor_ca", price: 750_000}
      ]

      {merged, merge_count} = ScrapeListings.merge_by_mls_id(listings)

      assert merge_count == 0
      assert length(merged) == 2
    end

    test "listings without mls_id pass through unchanged" do
      listings = [
        %{mls_id: nil, address: "No MLS", listing_source: "realtor_ca", price: 500_000},
        %{address: "Also No MLS", listing_source: "house_sigma", price: 600_000}
      ]

      {merged, merge_count} = ScrapeListings.merge_by_mls_id(listings)

      assert merge_count == 0
      assert length(merged) == 2
    end

    test "same mls_id from both sources are merged" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Realtor St",
          listing_source: "realtor_ca",
          price: 800_000,
          lat: 51.05,
          lng: -114.07,
          sold_price: nil,
          sold_date: nil,
          year_built: nil
        },
        %{
          mls_id: "A1111",
          address: "123 HouseSigma St",
          listing_source: "house_sigma",
          price: 790_000,
          lat: 51.06,
          lng: -114.08,
          sold_price: 780_000,
          sold_date: ~D[2025-12-01],
          year_built: 2005
        }
      ]

      {merged, merge_count} = ScrapeListings.merge_by_mls_id(listings)

      assert merge_count == 1
      assert length(merged) == 1

      listing = List.first(merged)
      assert listing[:mls_id] == "A1111"
    end

    test "realtor.ca address, lat, lng preferred over house_sigma" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Realtor St",
          listing_source: "realtor_ca",
          price: 800_000,
          lat: 51.05,
          lng: -114.07
        },
        %{
          mls_id: "A1111",
          address: "123 HouseSigma St",
          listing_source: "house_sigma",
          price: 790_000,
          lat: 51.06,
          lng: -114.08
        }
      ]

      {[listing], _} = ScrapeListings.merge_by_mls_id(listings)

      assert listing[:address] == "123 Realtor St"
      assert listing[:lat] == 51.05
      assert listing[:lng] == -114.07
    end

    test "highest price wins" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "realtor_ca",
          price: 800_000
        },
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "house_sigma",
          price: 820_000
        }
      ]

      {[listing], _} = ScrapeListings.merge_by_mls_id(listings)

      assert listing[:price] == 820_000
    end

    test "house_sigma sold data preferred" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "realtor_ca",
          price: 800_000,
          sold_price: 795_000,
          sold_date: ~D[2025-11-01]
        },
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "house_sigma",
          price: 800_000,
          sold_price: 790_000,
          sold_date: ~D[2025-12-15]
        }
      ]

      {[listing], _} = ScrapeListings.merge_by_mls_id(listings)

      assert listing[:sold_price] == 790_000
      assert listing[:sold_date] == ~D[2025-12-15]
    end

    test "non-nil values fill in from either source" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "realtor_ca",
          price: 800_000,
          year_built: nil,
          property_type: "Detached",
          sqft: nil
        },
        %{
          mls_id: "A1111",
          address: "123 Main St",
          listing_source: "house_sigma",
          price: 800_000,
          year_built: 2005,
          property_type: nil,
          sqft: 2000
        }
      ]

      {[listing], _} = ScrapeListings.merge_by_mls_id(listings)

      assert listing[:year_built] == 2005
      assert listing[:property_type] == "Detached"
      assert listing[:sqft] == 2000
    end

    test "mixed: some listings merge, some unique" do
      listings = [
        %{mls_id: "A1111", address: "Shared", listing_source: "realtor_ca", price: 800_000},
        %{mls_id: "A1111", address: "Shared HS", listing_source: "house_sigma", price: 800_000},
        %{mls_id: "A2222", address: "Only RC", listing_source: "realtor_ca", price: 750_000},
        %{mls_id: "A3333", address: "Only HS", listing_source: "house_sigma", price: 700_000}
      ]

      {merged, merge_count} = ScrapeListings.merge_by_mls_id(listings)

      assert merge_count == 1
      assert length(merged) == 3
    end

    test "realtor.ca address nil falls back to house_sigma address" do
      listings = [
        %{
          mls_id: "A1111",
          address: nil,
          listing_source: "realtor_ca",
          price: 800_000,
          lat: nil,
          lng: nil
        },
        %{
          mls_id: "A1111",
          address: "123 HS St",
          listing_source: "house_sigma",
          price: 800_000,
          lat: 51.05,
          lng: -114.07
        }
      ]

      {[listing], _} = ScrapeListings.merge_by_mls_id(listings)

      # Realtor.ca address is nil, so house_sigma's address fills in via non-nil merge
      assert listing[:address] == "123 HS St"
      # lat/lng from realtor are nil, so house_sigma's values fill in
      assert listing[:lat] == 51.05
      assert listing[:lng] == -114.07
    end
  end

  # --- upsert_and_record_prices/1 tests ---

  describe "upsert_and_record_prices/1" do
    test "inserts new listings" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url()
        }
      ]

      {inserts, updates, failures} = ScrapeListings.upsert_and_record_prices(listings)

      assert inserts == 1
      assert updates == 0
      assert failures == 0

      # Verify the listing was created in DB
      [db_listing] = Listings.list_listings()
      assert db_listing.mls_id == "A1111"
      assert db_listing.price == 800_000
    end

    test "updates existing listings on same mls_id" do
      # First insert
      listing_url = unique_url()

      {:ok, _} =
        Listings.upsert_listing(%{
          mls_id: "A1111",
          address: "123 Main St",
          price: 750_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: listing_url
        })

      # Update via worker (same mls_id, different price)
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St Updated",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: listing_url
        }
      ]

      {inserts, updates, failures} = ScrapeListings.upsert_and_record_prices(listings)

      assert inserts == 0
      assert updates == 1
      assert failures == 0

      # Verify the listing was updated
      [db_listing] = Listings.list_listings()
      assert db_listing.price == 800_000
    end

    test "records list price change after upsert" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url()
        }
      ]

      ScrapeListings.upsert_and_record_prices(listings)

      # Check price history
      [db_listing] = Listings.list_listings()

      histories =
        PriceHistory
        |> where([ph], ph.listing_id == ^db_listing.id)
        |> Repo.all()

      assert length(histories) == 1
      assert List.first(histories).price == 800_000
      assert List.first(histories).price_type == "list"
    end

    test "records sold price change after upsert" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          sold_price: 790_000,
          status: "sold",
          listing_source: "house_sigma",
          listing_url: unique_url()
        }
      ]

      ScrapeListings.upsert_and_record_prices(listings)

      [db_listing] = Listings.list_listings()

      histories =
        PriceHistory
        |> where([ph], ph.listing_id == ^db_listing.id)
        |> order_by([ph], asc: ph.price_type)
        |> Repo.all()

      assert length(histories) == 2

      list_history = Enum.find(histories, &(&1.price_type == "list"))
      sold_history = Enum.find(histories, &(&1.price_type == "sold"))

      assert list_history.price == 800_000
      assert sold_history.price == 790_000
    end

    test "does not record price change when price unchanged" do
      listing_url = unique_url()

      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: listing_url
        }
      ]

      # First run
      ScrapeListings.upsert_and_record_prices(listings)

      # Second run with same price
      Process.sleep(1_100)
      ScrapeListings.upsert_and_record_prices(listings)

      [db_listing] = Listings.list_listings()

      histories =
        PriceHistory
        |> where([ph], ph.listing_id == ^db_listing.id)
        |> Repo.all()

      # Only one entry since price didn't change
      assert length(histories) == 1
    end

    test "strips price_history key before upsert" do
      listings = [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url(),
          price_history: [%{"date" => "2025-01-01", "price" => "$750,000"}]
        }
      ]

      # Should not crash even though price_history is not a schema field
      {inserts, _updates, failures} = ScrapeListings.upsert_and_record_prices(listings)

      assert inserts == 1
      assert failures == 0
    end
  end

  # --- run_scrapers/2 integration tests ---

  describe "run_scrapers/2" do
    test "runs both scrapers and upserts merged results" do
      Process.put(:mock_realtor_listings, [
        %{
          mls_id: "A1111",
          address: "123 Realtor St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url()
        }
      ])

      Process.put(:mock_house_sigma_listings, [
        %{
          mls_id: "A2222",
          address: "456 HS Ave",
          price: 750_000,
          status: "active",
          listing_source: "house_sigma",
          listing_url: unique_url()
        }
      ])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, MockHouseSigma],
                 []
               )

      all = Listings.list_listings()
      assert length(all) == 2
    end

    test "handles one scraper failing while other succeeds" do
      Process.put(:mock_realtor_listings, [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url()
        }
      ])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, FailingScraper],
                 []
               )

      # The successful scraper's listing should still be saved
      all = Listings.list_listings()
      assert length(all) == 1
      assert List.first(all).mls_id == "A1111"
    end

    test "handles both scrapers failing" do
      assert :ok =
               ScrapeListings.run_scrapers(
                 [FailingScraper, FailingScraper],
                 []
               )

      # No listings should be in DB
      assert Listings.list_listings() == []
    end

    test "merges same mls_id from both scrapers before upserting" do
      # Realtor.ca version
      Process.put(:mock_realtor_listings, [
        %{
          mls_id: "A1111",
          address: "123 Realtor St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: "https://realtor.ca/1",
          lat: 51.05,
          lng: -114.07,
          year_built: nil,
          sold_price: nil,
          sold_date: nil
        }
      ])

      # HouseSigma version with different data
      Process.put(:mock_house_sigma_listings, [
        %{
          mls_id: "A1111",
          address: "123 HS St",
          price: 810_000,
          status: "sold",
          listing_source: "house_sigma",
          listing_url: "https://housesigma.com/1",
          lat: 51.06,
          lng: -114.08,
          year_built: 2005,
          sold_price: 790_000,
          sold_date: ~D[2025-12-01]
        }
      ])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, MockHouseSigma],
                 []
               )

      # Should be merged into ONE record
      all = Listings.list_listings()
      assert length(all) == 1

      listing = List.first(all)
      assert listing.mls_id == "A1111"

      # Realtor.ca address, lat, lng preferred
      assert listing.address == "123 Realtor St"
      assert listing.lat == 51.05
      assert listing.lng == -114.07

      # Highest price wins
      assert listing.price == 810_000

      # HouseSigma sold data preferred
      assert listing.sold_price == 790_000
      assert listing.sold_date == ~D[2025-12-01]

      # Non-nil from house_sigma fills in
      assert listing.year_built == 2005
    end

    test "records price changes for merged listings" do
      Process.put(:mock_realtor_listings, [
        %{
          mls_id: "A1111",
          address: "123 Main St",
          price: 800_000,
          status: "sold",
          listing_source: "realtor_ca",
          listing_url: unique_url(),
          sold_price: 790_000
        }
      ])

      Process.put(:mock_house_sigma_listings, [])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, MockHouseSigma],
                 []
               )

      [listing] = Listings.list_listings()

      histories =
        PriceHistory
        |> where([ph], ph.listing_id == ^listing.id)
        |> order_by([ph], asc: ph.price_type)
        |> Repo.all()

      assert length(histories) == 2
      assert Enum.find(histories, &(&1.price_type == "list")).price == 800_000
      assert Enum.find(histories, &(&1.price_type == "sold")).price == 790_000
    end

    test "listings not in current scrape are NOT delisted" do
      # Pre-existing listing not returned by scrapers
      listing_fixture(%{
        mls_id: "A9999",
        address: "999 Old St",
        price: 500_000,
        status: "active",
        listing_url: unique_url()
      })

      # Scrapers return different listings
      Process.put(:mock_realtor_listings, [
        %{
          mls_id: "A1111",
          address: "123 New St",
          price: 800_000,
          status: "active",
          listing_source: "realtor_ca",
          listing_url: unique_url()
        }
      ])

      Process.put(:mock_house_sigma_listings, [])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, MockHouseSigma],
                 []
               )

      # Both old and new listings should be in DB
      all = Listings.list_listings()
      assert length(all) == 2

      old = Enum.find(all, &(&1.mls_id == "A9999"))
      assert old.status == "active"
    end

    test "empty scraper results produce no inserts" do
      Process.put(:mock_realtor_listings, [])
      Process.put(:mock_house_sigma_listings, [])

      assert :ok =
               ScrapeListings.run_scrapers(
                 [MockRealtorCa, MockHouseSigma],
                 []
               )

      assert Listings.list_listings() == []
    end
  end
end
