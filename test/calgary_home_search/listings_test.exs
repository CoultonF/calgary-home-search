defmodule CalgaryHomeSearch.ListingsTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Listings

  describe "listings" do
    alias CalgaryHomeSearch.Listings.Listing

    import CalgaryHomeSearch.ListingsFixtures

    @invalid_attrs %{status: nil, address: nil}

    test "list_listings/0 returns all listings" do
      listing = listing_fixture()
      assert Listings.list_listings() == [listing]
    end

    test "get_listing!/1 returns the listing with given id" do
      listing = listing_fixture()
      assert Listings.get_listing!(listing.id) == listing
    end

    test "create_listing/1 with valid data creates a listing" do
      valid_attrs = %{
        status: "active",
        address: "456 Centre St N",
        price: 550_000,
        bedrooms: 4,
        bathrooms: 2.5,
        sqft: 2000,
        listing_url: "https://example.com/456",
        listing_source: "realtor_ca",
        notes: "nice place",
        lat: 51.06,
        lng: -114.07
      }

      assert {:ok, %Listing{} = listing} = Listings.create_listing(valid_attrs)
      assert listing.status == "active"
      assert listing.address == "456 Centre St N"
      assert listing.price == 550_000
      assert listing.bedrooms == 4
      assert listing.bathrooms == 2.5
      assert listing.sqft == 2000
      assert listing.listing_url == "https://example.com/456"
      assert listing.listing_source == "realtor_ca"
      assert listing.notes == "nice place"
      assert listing.lat == 51.06
      assert listing.lng == -114.07
    end

    test "create_listing/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Listings.create_listing(@invalid_attrs)
    end

    test "update_listing/2 with valid data updates the listing" do
      listing = listing_fixture()

      update_attrs = %{
        status: "watching",
        address: "789 Updated Ave",
        price: 600_000,
        bedrooms: 5,
        bathrooms: 3.0,
        sqft: 2500,
        listing_url: "https://example.com/789",
        listing_source: "house_sigma",
        notes: "updated notes",
        lat: 51.07,
        lng: -114.08
      }

      assert {:ok, %Listing{} = listing} = Listings.update_listing(listing, update_attrs)
      assert listing.status == "watching"
      assert listing.address == "789 Updated Ave"
      assert listing.price == 600_000
      assert listing.bedrooms == 5
      assert listing.bathrooms == 3.0
      assert listing.sqft == 2500
      assert listing.listing_url == "https://example.com/789"
      assert listing.listing_source == "house_sigma"
      assert listing.notes == "updated notes"
      assert listing.lat == 51.07
      assert listing.lng == -114.08
    end

    test "update_listing/2 with invalid data returns error changeset" do
      listing = listing_fixture()
      assert {:error, %Ecto.Changeset{}} = Listings.update_listing(listing, @invalid_attrs)
      assert listing == Listings.get_listing!(listing.id)
    end

    test "delete_listing/1 deletes the listing" do
      listing = listing_fixture()
      assert {:ok, %Listing{}} = Listings.delete_listing(listing)
      assert_raise Ecto.NoResultsError, fn -> Listings.get_listing!(listing.id) end
    end

    test "change_listing/1 returns a listing changeset" do
      listing = listing_fixture()
      assert %Ecto.Changeset{} = Listings.change_listing(listing)
    end
  end
end
