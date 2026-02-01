defmodule CalgaryHomeSearch.ListingsFilterTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Listings

  import CalgaryHomeSearch.ListingsFixtures
  import CalgaryHomeSearch.NeighbourhoodsFixtures

  # Helper to create a listing with a unique listing_url
  defp create_listing(attrs) do
    unique = System.unique_integer([:positive])

    listing_fixture(
      Map.merge(
        %{listing_url: "https://example.com/listing/#{unique}"},
        attrs
      )
    )
  end

  describe "list_listings/1 filter by status" do
    test "returns only listings matching the given status" do
      active = create_listing(%{status: "active", address: "100 Active St"})
      _sold = create_listing(%{status: "sold", address: "200 Sold Ave"})
      _watching = create_listing(%{status: "watching", address: "300 Watch Blvd"})

      results = Listings.list_listings(%{"status" => "active"})
      assert length(results) == 1
      assert hd(results).id == active.id
    end

    test "returns all listings when status is empty string" do
      create_listing(%{status: "active", address: "100 Active St"})
      create_listing(%{status: "sold", address: "200 Sold Ave"})

      results = Listings.list_listings(%{"status" => ""})
      assert length(results) == 2
    end

    test "returns all listings when status filter is not provided" do
      create_listing(%{status: "active", address: "100 Active St"})
      create_listing(%{status: "sold", address: "200 Sold Ave"})

      results = Listings.list_listings(%{})
      assert length(results) == 2
    end
  end

  describe "list_listings/1 filter by price range" do
    test "returns listings at or above price_min" do
      cheap = create_listing(%{price: 200_000, address: "100 Cheap St"})
      _expensive = create_listing(%{price: 800_000, address: "200 Pricey Ave"})
      mid = create_listing(%{price: 500_000, address: "300 Mid Blvd"})

      results = Listings.list_listings(%{"price_min" => "400000"})
      result_ids = Enum.map(results, & &1.id)
      assert mid.id in result_ids
      refute cheap.id in result_ids
    end

    test "returns listings at or below price_max" do
      _cheap = create_listing(%{price: 200_000, address: "100 Cheap St"})
      expensive = create_listing(%{price: 800_000, address: "200 Pricey Ave"})
      _mid = create_listing(%{price: 500_000, address: "300 Mid Blvd"})

      results = Listings.list_listings(%{"price_max" => "500000"})
      result_ids = Enum.map(results, & &1.id)
      refute expensive.id in result_ids
      assert length(results) == 2
    end

    test "returns listings within price range when both min and max provided" do
      _cheap = create_listing(%{price: 200_000, address: "100 Cheap St"})
      _expensive = create_listing(%{price: 800_000, address: "200 Pricey Ave"})
      mid = create_listing(%{price: 500_000, address: "300 Mid Blvd"})

      results = Listings.list_listings(%{"price_min" => "400000", "price_max" => "600000"})
      assert length(results) == 1
      assert hd(results).id == mid.id
    end

    test "ignores price_min when it is an empty string" do
      create_listing(%{price: 200_000, address: "100 Cheap St"})
      create_listing(%{price: 800_000, address: "200 Pricey Ave"})

      results = Listings.list_listings(%{"price_min" => ""})
      assert length(results) == 2
    end

    test "ignores price_min when it is not a valid integer" do
      create_listing(%{price: 200_000, address: "100 Cheap St"})
      create_listing(%{price: 800_000, address: "200 Pricey Ave"})

      results = Listings.list_listings(%{"price_min" => "abc"})
      assert length(results) == 2
    end
  end

  describe "list_listings/1 filter by bedrooms" do
    test "returns listings with at least bedrooms_min bedrooms" do
      _small = create_listing(%{bedrooms: 1, address: "100 Small St"})
      medium = create_listing(%{bedrooms: 3, address: "200 Medium Ave"})
      large = create_listing(%{bedrooms: 5, address: "300 Large Blvd"})

      results = Listings.list_listings(%{"bedrooms_min" => "3"})
      result_ids = Enum.map(results, & &1.id)
      assert medium.id in result_ids
      assert large.id in result_ids
      assert length(results) == 2
    end

    test "ignores bedrooms_min when it is an empty string" do
      create_listing(%{bedrooms: 1, address: "100 Small St"})
      create_listing(%{bedrooms: 5, address: "200 Large Ave"})

      results = Listings.list_listings(%{"bedrooms_min" => ""})
      assert length(results) == 2
    end
  end

  describe "list_listings/1 filter by neighbourhood" do
    test "returns only listings belonging to the given neighbourhood" do
      neighbourhood = neighbourhood_fixture(%{name: "Beltline"})
      other_neighbourhood = neighbourhood_fixture(%{name: "Kensington"})

      in_beltline =
        create_listing(%{
          address: "100 Beltline St",
          neighbourhood_id: neighbourhood.id
        })

      _in_kensington =
        create_listing(%{
          address: "200 Kensington Ave",
          neighbourhood_id: other_neighbourhood.id
        })

      _no_neighbourhood = create_listing(%{address: "300 Nowhere Blvd"})

      results = Listings.list_listings(%{"neighbourhood_id" => neighbourhood.id})
      assert length(results) == 1
      assert hd(results).id == in_beltline.id
    end

    test "ignores neighbourhood_id when it is an empty string" do
      neighbourhood = neighbourhood_fixture(%{name: "Beltline"})

      create_listing(%{
        address: "100 Beltline St",
        neighbourhood_id: neighbourhood.id
      })

      create_listing(%{address: "200 Nowhere Blvd"})

      results = Listings.list_listings(%{"neighbourhood_id" => ""})
      assert length(results) == 2
    end
  end

  describe "list_listings/1 address search" do
    test "returns listings matching address substring (case-insensitive)" do
      main = create_listing(%{address: "123 Main Street NW"})
      _oak = create_listing(%{address: "456 Oak Avenue SE"})

      results = Listings.list_listings(%{"address" => "main"})
      assert length(results) == 1
      assert hd(results).id == main.id
    end

    test "address search is case-insensitive" do
      upper = create_listing(%{address: "789 DOWNTOWN BLVD"})

      results = Listings.list_listings(%{"address" => "downtown"})
      assert length(results) == 1
      assert hd(results).id == upper.id
    end

    test "address search matches partial strings" do
      listing = create_listing(%{address: "100 Centre Street N"})

      results = Listings.list_listings(%{"address" => "Centre"})
      assert length(results) == 1
      assert hd(results).id == listing.id
    end

    test "ignores address when it is an empty string" do
      create_listing(%{address: "100 Main St"})
      create_listing(%{address: "200 Oak Ave"})

      results = Listings.list_listings(%{"address" => ""})
      assert length(results) == 2
    end
  end

  describe "list_listings/1 sorting" do
    test "sorts by price ascending with price_asc" do
      expensive = create_listing(%{price: 800_000, address: "200 Pricey Ave"})
      cheap = create_listing(%{price: 200_000, address: "100 Cheap St"})
      mid = create_listing(%{price: 500_000, address: "300 Mid Blvd"})

      results = Listings.list_listings(%{"sort" => "price_asc"})
      result_ids = Enum.map(results, & &1.id)
      assert result_ids == [cheap.id, mid.id, expensive.id]
    end

    test "sorts by price descending with price_desc" do
      expensive = create_listing(%{price: 800_000, address: "200 Pricey Ave"})
      cheap = create_listing(%{price: 200_000, address: "100 Cheap St"})
      mid = create_listing(%{price: 500_000, address: "300 Mid Blvd"})

      results = Listings.list_listings(%{"sort" => "price_desc"})
      result_ids = Enum.map(results, & &1.id)
      assert result_ids == [expensive.id, mid.id, cheap.id]
    end

    test "sorts by newest first with newest" do
      first = create_listing(%{address: "100 First St"})
      # Sleep 1 second to ensure different inserted_at (utc_datetime has second precision)
      Process.sleep(1_100)
      second = create_listing(%{address: "200 Second Ave"})

      results = Listings.list_listings(%{"sort" => "newest"})
      result_ids = Enum.map(results, & &1.id)
      assert result_ids == [second.id, first.id]
    end

    test "nil prices sort last with price_asc" do
      with_price = create_listing(%{price: 300_000, address: "100 Priced St"})
      no_price = create_listing(%{price: nil, address: "200 No Price Ave"})

      results = Listings.list_listings(%{"sort" => "price_asc"})
      result_ids = Enum.map(results, & &1.id)
      assert result_ids == [with_price.id, no_price.id]
    end
  end

  describe "list_listings/1 combining multiple filters" do
    test "combines status and price range filters" do
      _active_cheap =
        create_listing(%{status: "active", price: 200_000, address: "100 Cheap Active"})

      active_expensive =
        create_listing(%{status: "active", price: 800_000, address: "200 Pricey Active"})

      _sold_expensive =
        create_listing(%{status: "sold", price: 800_000, address: "300 Pricey Sold"})

      results =
        Listings.list_listings(%{
          "status" => "active",
          "price_min" => "500000"
        })

      assert length(results) == 1
      assert hd(results).id == active_expensive.id
    end

    test "combines status, bedrooms, and address filters" do
      target =
        create_listing(%{
          status: "active",
          bedrooms: 4,
          address: "100 Downtown Way NW"
        })

      _wrong_status =
        create_listing(%{
          status: "sold",
          bedrooms: 4,
          address: "200 Downtown Ave SE"
        })

      _wrong_bedrooms =
        create_listing(%{
          status: "active",
          bedrooms: 1,
          address: "300 Downtown Blvd SW"
        })

      _wrong_address =
        create_listing(%{
          status: "active",
          bedrooms: 4,
          address: "400 Suburban Rd NE"
        })

      results =
        Listings.list_listings(%{
          "status" => "active",
          "bedrooms_min" => "3",
          "address" => "Downtown"
        })

      assert length(results) == 1
      assert hd(results).id == target.id
    end

    test "combines neighbourhood and price filters" do
      neighbourhood = neighbourhood_fixture(%{name: "Bridgeland"})

      target =
        create_listing(%{
          price: 500_000,
          address: "100 Bridgeland St",
          neighbourhood_id: neighbourhood.id
        })

      _wrong_neighbourhood =
        create_listing(%{
          price: 500_000,
          address: "200 Other Place"
        })

      _wrong_price =
        create_listing(%{
          price: 100_000,
          address: "300 Bridgeland Ave",
          neighbourhood_id: neighbourhood.id
        })

      results =
        Listings.list_listings(%{
          "neighbourhood_id" => neighbourhood.id,
          "price_min" => "400000"
        })

      assert length(results) == 1
      assert hd(results).id == target.id
    end

    test "combines filters with sort" do
      neighbourhood = neighbourhood_fixture(%{name: "Mission"})

      expensive =
        create_listing(%{
          status: "active",
          price: 700_000,
          address: "100 Mission St",
          neighbourhood_id: neighbourhood.id
        })

      cheap =
        create_listing(%{
          status: "active",
          price: 400_000,
          address: "200 Mission Ave",
          neighbourhood_id: neighbourhood.id
        })

      _excluded =
        create_listing(%{
          status: "sold",
          price: 500_000,
          address: "300 Mission Blvd",
          neighbourhood_id: neighbourhood.id
        })

      results =
        Listings.list_listings(%{
          "status" => "active",
          "neighbourhood_id" => neighbourhood.id,
          "sort" => "price_asc"
        })

      result_ids = Enum.map(results, & &1.id)
      assert result_ids == [cheap.id, expensive.id]
    end

    test "returns empty list when no listings match combined filters" do
      create_listing(%{status: "active", price: 200_000, address: "100 Cheap St"})
      create_listing(%{status: "sold", price: 800_000, address: "200 Pricey Ave"})

      results =
        Listings.list_listings(%{
          "status" => "active",
          "price_min" => "900000"
        })

      assert results == []
    end
  end

  describe "list_listings/1 with no filters" do
    test "returns all listings when called with empty map" do
      l1 = create_listing(%{address: "100 First St"})
      l2 = create_listing(%{address: "200 Second Ave"})

      results = Listings.list_listings(%{})
      result_ids = Enum.map(results, & &1.id)
      assert l1.id in result_ids
      assert l2.id in result_ids
      assert length(results) == 2
    end

    test "returns all listings when called with no arguments" do
      l1 = create_listing(%{address: "100 First St"})
      l2 = create_listing(%{address: "200 Second Ave"})

      results = Listings.list_listings()
      result_ids = Enum.map(results, & &1.id)
      assert l1.id in result_ids
      assert l2.id in result_ids
      assert length(results) == 2
    end
  end
end
