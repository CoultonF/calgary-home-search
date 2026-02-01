defmodule CalgaryHomeSearchWeb.ListingLiveTest do
  use CalgaryHomeSearchWeb.ConnCase

  import Phoenix.LiveViewTest
  import CalgaryHomeSearch.ListingsFixtures

  @create_attrs %{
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
  @update_attrs %{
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
  @invalid_attrs %{status: nil, address: nil}
  defp create_listing(_) do
    listing = listing_fixture()

    %{listing: listing}
  end

  describe "Index" do
    setup [:create_listing]

    test "lists all listings", %{conn: conn, listing: listing} do
      {:ok, _index_live, html} = live(conn, ~p"/listings")

      assert html =~ "Listings"
      assert html =~ listing.address
    end

    test "saves new listing", %{conn: conn} do
      {:ok, index_live, _html} = live(conn, ~p"/listings")

      assert {:ok, form_live, _} =
               index_live
               |> element("a", "New Listing")
               |> render_click()
               |> follow_redirect(conn, ~p"/listings/new")

      assert render(form_live) =~ "New Listing"

      assert form_live
             |> form("#listing-form", listing: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, index_live, _html} =
               form_live
               |> form("#listing-form", listing: @create_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/listings")

      html = render(index_live)
      assert html =~ "Listing created successfully"
      assert html =~ "456 Centre St N"
    end

    test "updates listing in listing", %{conn: conn, listing: listing} do
      {:ok, index_live, _html} = live(conn, ~p"/listings")

      assert {:ok, form_live, _html} =
               index_live
               |> element("#listings-#{listing.id} a", "Edit")
               |> render_click()
               |> follow_redirect(conn, ~p"/listings/#{listing}/edit")

      assert render(form_live) =~ "Edit Listing"

      assert form_live
             |> form("#listing-form", listing: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, index_live, _html} =
               form_live
               |> form("#listing-form", listing: @update_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/listings")

      html = render(index_live)
      assert html =~ "Listing updated successfully"
      assert html =~ "789 Updated Ave"
    end

    test "deletes listing in listing", %{conn: conn, listing: listing} do
      {:ok, index_live, _html} = live(conn, ~p"/listings")

      assert index_live |> element("#listings-#{listing.id} a", "Delete") |> render_click()
      refute has_element?(index_live, "#listings-#{listing.id}")
    end
  end

  describe "Show" do
    setup [:create_listing]

    test "displays listing", %{conn: conn, listing: listing} do
      {:ok, _show_live, html} = live(conn, ~p"/listings/#{listing}")

      assert html =~ "Show Listing"
      assert html =~ listing.address
    end

    test "updates listing and returns to show", %{conn: conn, listing: listing} do
      {:ok, show_live, _html} = live(conn, ~p"/listings/#{listing}")

      assert {:ok, form_live, _} =
               show_live
               |> element("a", "Edit")
               |> render_click()
               |> follow_redirect(conn, ~p"/listings/#{listing}/edit?return_to=show")

      assert render(form_live) =~ "Edit Listing"

      assert form_live
             |> form("#listing-form", listing: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, show_live, _html} =
               form_live
               |> form("#listing-form", listing: @update_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/listings/#{listing}")

      html = render(show_live)
      assert html =~ "Listing updated successfully"
      assert html =~ "789 Updated Ave"
    end
  end
end
