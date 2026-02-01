defmodule CalgaryHomeSearchWeb.ListingLive.Index do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Listings.Listing
  alias CalgaryHomeSearch.Neighbourhoods

  @filter_keys ~w(address sort status price_min price_max bedrooms_min neighbourhood_id)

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

      <div
        id="listings-map"
        phx-hook="MapHook"
        class="mb-6 w-full h-[400px] rounded-lg border border-zinc-200 overflow-hidden"
      >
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

    {:ok,
     socket
     |> assign(:page_title, "Listings")
     |> assign(:neighbourhood_options, neighbourhood_options)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = params_to_filters(params)
    listings = list_listings(filters)

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: :filters))
     |> stream(:listings, listings, reset: true)
     |> push_listing_markers(listings)}
  end

  @impl true
  def handle_event("map_ready", _params, socket) do
    listings = list_listings(socket.assigns.filters)
    {:noreply, push_listing_markers(socket, listings)}
  end

  def handle_event("filter", %{"filters" => filter_params}, socket) do
    filters = normalize_filters(filter_params)
    query_params = filters_to_query_params(filters)

    {:noreply, push_patch(socket, to: ~p"/listings?#{query_params}")}
  end

  def handle_event("listing_clicked", %{"id" => _id}, socket) do
    {:noreply, socket}
  end

  def handle_event("map_click", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("delete", %{"id" => id}, socket) do
    listing = Listings.get_listing!(id)
    {:ok, _} = Listings.delete_listing(listing)

    {:noreply, stream_delete(socket, :listings, listing)}
  end

  defp params_to_filters(params) do
    Enum.reduce(@filter_keys, default_filters(), fn key, acc ->
      case Map.get(params, key) do
        nil -> acc
        "" -> acc
        value -> Map.put(acc, key, value)
      end
    end)
  end

  defp filters_to_query_params(filters) do
    filters
    |> Enum.reject(fn {_k, v} -> v == "" or is_nil(v) end)
    |> Map.new()
  end

  defp push_listing_markers(socket, listings) do
    listing_data =
      Enum.map(listings, fn listing ->
        %{
          id: listing.id,
          address: listing.address,
          price: listing.price,
          status: listing.status,
          lat: listing.lat,
          lng: listing.lng
        }
      end)

    push_event(socket, "update_listings", %{listings: listing_data})
  end

  defp default_filters do
    Map.new(@filter_keys, fn key -> {key, ""} end)
  end

  defp normalize_filters(params) do
    Map.new(@filter_keys, fn key -> {key, Map.get(params, key, "")} end)
  end

  defp list_listings(filters) do
    Listings.list_listings(filters)
  end
end
