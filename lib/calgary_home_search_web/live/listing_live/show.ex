defmodule CalgaryHomeSearchWeb.ListingLive.Show do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Listings

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Listing {@listing.id}
        <:subtitle>This is a listing record from your database.</:subtitle>
        <:actions>
          <.button navigate={~p"/listings"}>
            <.icon name="hero-arrow-left" />
          </.button>
          <.button variant="primary" navigate={~p"/listings/#{@listing}/edit?return_to=show"}>
            <.icon name="hero-pencil-square" /> Edit listing
          </.button>
        </:actions>
      </.header>

      <.list>
        <:item title="Address">{@listing.address}</:item>
        <:item title="Price">{@listing.price}</:item>
        <:item title="Bedrooms">{@listing.bedrooms}</:item>
        <:item title="Bathrooms">{@listing.bathrooms}</:item>
        <:item title="Sqft">{@listing.sqft}</:item>
        <:item title="Listing url">{@listing.listing_url}</:item>
        <:item title="Listing source">{@listing.listing_source}</:item>
        <:item title="Status">{@listing.status}</:item>
        <:item title="Notes">{@listing.notes}</:item>
        <:item title="Lat">{@listing.lat}</:item>
        <:item title="Lng">{@listing.lng}</:item>
      </.list>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Show Listing")
     |> assign(:listing, Listings.get_listing!(id))}
  end
end
