defmodule CalgaryHomeSearchWeb.MapLive do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Repo

  import Ecto.Query

  @impl true
  def mount(_params, _session, socket) do
    layers = Repo.all(from l in Layer, where: not is_nil(l.geojson))
    listings = Listings.list_listings()

    {:ok,
     socket
     |> assign(:layers, layers)
     |> assign(:listings, listings)
     |> assign(:selected_listing, nil)
     |> assign(:layer_visibility, %{})}
  end

  @impl true
  def handle_event("map_ready", _params, socket) do
    layers = socket.assigns.layers

    layer_data =
      Enum.map(layers, fn layer ->
        %{
          id: layer.id,
          name: layer.name,
          layer_type: layer.layer_type,
          geojson: layer.geojson,
          color: layer_color(layer.name)
        }
      end)

    listing_data =
      Enum.map(socket.assigns.listings, fn listing ->
        %{
          id: listing.id,
          address: listing.address,
          price: listing.price,
          status: listing.status,
          lat: listing.lat,
          lng: listing.lng
        }
      end)

    {:noreply,
     socket
     |> push_event("update_layers", %{layers: layer_data})
     |> push_event("update_listings", %{listings: listing_data})}
  end

  @impl true
  def handle_event("map_click", %{"lat" => _lat, "lng" => _lng}, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("listing_clicked", %{"id" => id}, socket) do
    listing = Listings.get_listing!(id)
    {:noreply, assign(socket, :selected_listing, listing)}
  end

  @impl true
  def handle_event("close_detail", _params, socket) do
    {:noreply, assign(socket, :selected_listing, nil)}
  end

  @impl true
  def handle_event("toggle_layer", %{"id" => id}, socket) do
    visibility = socket.assigns.layer_visibility
    current = Map.get(visibility, id, true)
    new_visibility = Map.put(visibility, id, !current)

    {:noreply,
     socket
     |> assign(:layer_visibility, new_visibility)
     |> push_event("toggle_layer", %{layer_id: id, visible: !current})}
  end

  defp layer_color("Community Boundaries"), do: "#0088aa"
  defp layer_color("Parks Pathways"), do: "#e67e22"
  defp layer_color("Parks and Bike Map"), do: "#27ae60"
  defp layer_color(_), do: "#666666"

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-screen flex flex-col">
      <div class="flex-1 relative">
        <div id="map" phx-hook="MapHook" class="w-full h-full"></div>

        <%!-- Layer controls --%>
        <div
          id="layer-controls"
          class="absolute top-4 right-4 bg-white/95 backdrop-blur-sm rounded-lg shadow-lg p-4 z-10 min-w-[200px]"
        >
          <h3 class="font-semibold text-sm mb-3 text-gray-700">Map Layers</h3>
          <div :for={layer <- @layers} class="flex items-center gap-2 mb-2">
            <input
              type="checkbox"
              id={"layer-toggle-#{layer.id}"}
              checked={Map.get(@layer_visibility, layer.id, true)}
              phx-click="toggle_layer"
              phx-value-id={layer.id}
              class="rounded border-gray-300"
            />
            <span
              class="inline-block w-3 h-3 rounded-sm flex-shrink-0"
              style={"background-color: #{layer_color(layer.name)}; opacity: 0.7;"}
            >
            </span>
            <label for={"layer-toggle-#{layer.id}"} class="text-sm text-gray-600 cursor-pointer">
              {layer.name}
            </label>
          </div>
        </div>

        <%!-- Layer legend --%>
        <div
          id="map-legend"
          class="absolute bottom-4 right-4 bg-white/95 backdrop-blur-sm rounded-lg shadow-lg p-3 z-10"
        >
          <h4 class="font-semibold text-xs mb-2 text-gray-700 uppercase tracking-wide">Legend</h4>
          <div class="space-y-1.5">
            <div class="flex items-center gap-2">
              <span
                class="inline-block w-4 h-3 rounded-sm border border-[#0088aa]/40 flex-shrink-0"
                style="background-color: #0088aa; opacity: 0.35;"
              >
              </span>
              <span class="text-xs text-gray-600">Community Boundaries</span>
            </div>
            <div class="flex items-center gap-2">
              <span
                class="inline-block w-4 h-0.5 rounded flex-shrink-0"
                style="background-color: #e67e22;"
              >
              </span>
              <span class="text-xs text-gray-600">Parks Pathways</span>
            </div>
            <div class="flex items-center gap-2">
              <span
                class="inline-block w-4 h-3 rounded-sm border border-[#27ae60]/40 flex-shrink-0"
                style="background-color: #27ae60; opacity: 0.35;"
              >
              </span>
              <span class="text-xs text-gray-600">Parks and Bike Map</span>
            </div>
          </div>
        </div>

        <%!-- Listing detail panel --%>
        <div
          :if={@selected_listing}
          class="absolute bottom-4 left-4 bg-white rounded-lg shadow-lg p-4 z-10 max-w-sm"
        >
          <div class="flex justify-between items-start mb-2">
            <h3 class="font-semibold">{@selected_listing.address}</h3>
            <button phx-click="close_detail" class="text-gray-400 hover:text-gray-600">
              &times;
            </button>
          </div>
          <div class="space-y-1 text-sm">
            <p :if={@selected_listing.price}>
              <span class="font-medium">Price:</span> ${format_number(@selected_listing.price)}
            </p>
            <p :if={@selected_listing.bedrooms}>
              <span class="font-medium">Beds:</span> {@selected_listing.bedrooms}
            </p>
            <p :if={@selected_listing.bathrooms}>
              <span class="font-medium">Baths:</span> {@selected_listing.bathrooms}
            </p>
            <p :if={@selected_listing.sqft}>
              <span class="font-medium">Sqft:</span> {format_number(@selected_listing.sqft)}
            </p>
            <p>
              <span class="font-medium">Status:</span>
              <span class={"px-2 py-0.5 rounded text-xs #{status_color(@selected_listing.status)}"}>
                {@selected_listing.status}
              </span>
            </p>
            <.link
              :if={@selected_listing.listing_url}
              href={@selected_listing.listing_url}
              target="_blank"
              class="text-blue-600 hover:underline"
            >
              View listing &rarr;
            </.link>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp format_number(nil), do: ""

  defp format_number(number) when is_integer(number) do
    number
    |> Integer.to_string()
    |> String.graphemes()
    |> Enum.reverse()
    |> Enum.chunk_every(3)
    |> Enum.join(",")
    |> String.reverse()
  end

  defp status_color("active"), do: "bg-green-100 text-green-800"
  defp status_color("watching"), do: "bg-blue-100 text-blue-800"
  defp status_color("offer"), do: "bg-yellow-100 text-yellow-800"
  defp status_color("sold"), do: "bg-gray-100 text-gray-800"
  defp status_color("delisted"), do: "bg-red-100 text-red-800"
  defp status_color("rejected"), do: "bg-orange-100 text-orange-800"
  defp status_color(_), do: "bg-gray-100 text-gray-800"
end
