defmodule CalgaryHomeSearch.ListingsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `CalgaryHomeSearch.Listings` context.
  """

  @doc """
  Generate a listing.
  """
  def listing_fixture(attrs \\ %{}) do
    {:ok, listing} =
      attrs
      |> Enum.into(%{
        address: "123 Test St SW",
        bathrooms: 2.5,
        bedrooms: 3,
        lat: 51.0447,
        listing_source: "realtor_ca",
        listing_url: "https://example.com/listing/123",
        lng: -114.0719,
        notes: "some notes",
        price: 450_000,
        sqft: 1500,
        status: "active"
      })
      |> CalgaryHomeSearch.Listings.create_listing()

    listing
  end
end
