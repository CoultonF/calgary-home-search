defmodule CalgaryHomeSearch.Listings.PriceHistoryTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Listings.PriceHistory

  import CalgaryHomeSearch.ListingsFixtures

  defp create_listing(attrs \\ %{}) do
    listing_fixture(
      Map.merge(
        %{listing_url: "https://example.com/listing/#{System.unique_integer([:positive])}"},
        attrs
      )
    )
  end

  describe "record_price_change/3" do
    test "inserts when no previous entry exists for listing + price_type" do
      listing = create_listing()

      assert {:ok, %PriceHistory{} = ph} =
               Listings.record_price_change(listing.id, 500_000, "list")

      assert ph.listing_id == listing.id
      assert ph.price == 500_000
      assert ph.price_type == "list"
      assert ph.recorded_at != nil
    end

    test "inserts when price differs from most recent entry" do
      listing = create_listing()

      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 500_000, "list")

      Process.sleep(1_100)

      assert {:ok, %PriceHistory{} = ph} =
               Listings.record_price_change(listing.id, 475_000, "list")

      assert ph.price == 475_000
    end

    test "returns :no_change when price is the same as most recent entry" do
      listing = create_listing()

      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 500_000, "list")
      assert {:ok, :no_change} = Listings.record_price_change(listing.id, 500_000, "list")
    end

    test "different price_types are tracked independently" do
      listing = create_listing()

      # Record a list price
      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 500_000, "list")

      # Record a sold price — different price_type, so always inserts
      assert {:ok, %PriceHistory{} = ph} =
               Listings.record_price_change(listing.id, 500_000, "sold")

      assert ph.price_type == "sold"
      assert ph.price == 500_000
    end

    test "same price for same price_type skips even with different price_type entries" do
      listing = create_listing()

      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 500_000, "list")
      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 480_000, "sold")

      # Same list price should skip
      assert {:ok, :no_change} = Listings.record_price_change(listing.id, 500_000, "list")
    end

    test "compares against the most recent entry, not older ones" do
      listing = create_listing()

      # Insert first price
      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 500_000, "list")
      Process.sleep(1_100)

      # Price changes
      assert {:ok, %PriceHistory{}} = Listings.record_price_change(listing.id, 475_000, "list")
      Process.sleep(1_100)

      # Try the original price again — differs from most recent (475k), so inserts
      assert {:ok, %PriceHistory{} = ph} =
               Listings.record_price_change(listing.id, 500_000, "list")

      assert ph.price == 500_000
    end
  end
end
