defmodule CalgaryHomeSearchWeb.ListingLive.Index do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Listings.Listing
  alias CalgaryHomeSearch.Neighbourhoods

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Listings
        <:actions>
          <.button variant="primary" navigate={~p"/listings/new"}>
            <.icon name="hero-plus" /> New Listing
          </.button>
        </:actions>
      </.header>

      <div id="listing-filters" class="mb-6 rounded-lg border border-zinc-200 bg-zinc-50 p-4">
        <.form for={@filter_form} id="filter-form" phx-change="filter">
          <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <.input
              field={@filter_form[:address]}
              type="text"
              label="Search by address"
              placeholder="Enter address..."
              phx-debounce="300"
            />
            <.input
              field={@filter_form[:sort]}
              type="select"
              label="Sort by"
              prompt="Default"
              options={[
                {"Price (low to high)", "price_asc"},
                {"Price (high to low)", "price_desc"},
                {"Newest first", "newest"}
              ]}
            />
            <.input
              field={@filter_form[:status]}
              type="select"
              label="Status"
              prompt="All statuses"
              options={Enum.map(Listing.statuses(), &{String.capitalize(&1), &1})}
            />
            <.input
              field={@filter_form[:price_min]}
              type="number"
              label="Min Price"
              placeholder="0"
              min="0"
              step="1000"
            />
            <.input
              field={@filter_form[:price_max]}
              type="number"
              label="Max Price"
              placeholder="Any"
              min="0"
              step="1000"
            />
            <.input
              field={@filter_form[:bedrooms_min]}
              type="select"
              label="Bedrooms (min)"
              prompt="Any"
              options={[{"1+", "1"}, {"2+", "2"}, {"3+", "3"}, {"4+", "4"}, {"5+", "5"}]}
            />
            <.input
              field={@filter_form[:neighbourhood_id]}
              type="select"
              label="Neighbourhood"
              prompt="All neighbourhoods"
              options={@neighbourhood_options}
            />
          </div>
        </.form>
      </div>

      <.table
        id="listings"
        rows={@streams.listings}
        row_click={fn {_id, listing} -> JS.navigate(~p"/listings/#{listing}") end}
      >
        <:col :let={{_id, listing}} label="Address">{listing.address}</:col>
        <:col :let={{_id, listing}} label="Price">{listing.price}</:col>
        <:col :let={{_id, listing}} label="Bedrooms">{listing.bedrooms}</:col>
        <:col :let={{_id, listing}} label="Bathrooms">{listing.bathrooms}</:col>
        <:col :let={{_id, listing}} label="Sqft">{listing.sqft}</:col>
        <:col :let={{_id, listing}} label="Source">{listing.listing_source}</:col>
        <:col :let={{_id, listing}} label="Status">{listing.status}</:col>
        <:action :let={{_id, listing}}>
          <div class="sr-only">
            <.link navigate={~p"/listings/#{listing}"}>Show</.link>
          </div>
          <.link navigate={~p"/listings/#{listing}/edit"}>Edit</.link>
        </:action>
        <:action :let={{id, listing}}>
          <.link
            phx-click={JS.push("delete", value: %{id: listing.id}) |> hide("##{id}")}
            data-confirm="Are you sure?"
          >
            Delete
          </.link>
        </:action>
      </.table>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    neighbourhood_options =
      Neighbourhoods.list_neighbourhoods()
      |> Enum.sort_by(& &1.name)
      |> Enum.map(&{&1.name, &1.id})

    filters = default_filters()

    {:ok,
     socket
     |> assign(:page_title, "Listings")
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: :filters))
     |> assign(:neighbourhood_options, neighbourhood_options)
     |> stream(:listings, list_listings(filters), reset: true)}
  end

  @impl true
  def handle_event("filter", %{"filters" => filter_params}, socket) do
    filters = normalize_filters(filter_params)

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: :filters))
     |> stream(:listings, list_listings(filters), reset: true)}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    listing = Listings.get_listing!(id)
    {:ok, _} = Listings.delete_listing(listing)

    {:noreply, stream_delete(socket, :listings, listing)}
  end

  defp default_filters do
    %{
      "address" => "",
      "sort" => "",
      "status" => "",
      "price_min" => "",
      "price_max" => "",
      "bedrooms_min" => "",
      "neighbourhood_id" => ""
    }
  end

  defp normalize_filters(params) do
    %{
      "address" => Map.get(params, "address", ""),
      "sort" => Map.get(params, "sort", ""),
      "status" => Map.get(params, "status", ""),
      "price_min" => Map.get(params, "price_min", ""),
      "price_max" => Map.get(params, "price_max", ""),
      "bedrooms_min" => Map.get(params, "bedrooms_min", ""),
      "neighbourhood_id" => Map.get(params, "neighbourhood_id", "")
    }
  end

  defp list_listings(filters) do
    Listings.list_listings(filters)
  end
end
