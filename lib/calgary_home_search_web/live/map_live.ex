defmodule CalgaryHomeSearchWeb.MapLive do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Geo.Layer
  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Listings.Listing
  alias CalgaryHomeSearch.Neighbourhoods
  alias CalgaryHomeSearch.Repo

  import Ecto.Query

  # Calgary's quadrant dividing lines (Centre St / Bow River)
  @calgary_center_lat 51.0486
  @calgary_center_lng -114.0628

  @impl true
  def mount(_params, _session, socket) do
    layers = Repo.all(from l in Layer, where: not is_nil(l.geojson))
    filters = default_filters()
    listings = Listings.list_listings(filters)
    boundary_options = build_boundary_options(layers)

    {:ok,
     socket
     |> assign(:layers, layers)
     |> assign(:listings, listings)
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: :filters))
     |> assign(:boundary_options, boundary_options)
     |> assign(:neighbourhood_search, "")
     |> assign(:show_neighbourhood_dropdown, false)
     |> assign(:filtered_boundary_options, group_by_quadrant(boundary_options))
     |> assign(:selected_listing, nil)
     |> assign(:selected_neighbourhood, nil)
     |> assign(:selected_boundary_name, nil)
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

    {:noreply,
     socket
     |> push_event("update_layers", %{layers: layer_data})
     |> push_listings(socket.assigns.listings)}
  end

  @impl true
  def handle_event("map_click", %{"lat" => _lat, "lng" => _lng}, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) do
    filters = normalize_filters(params)
    listings = Listings.list_listings(filters)

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: :filters))
     |> assign(:listings, listings)
     |> push_listings(listings)}
  end

  @impl true
  def handle_event("listing_clicked", %{"id" => id}, socket) do
    listing = Listings.get_listing!(id)
    {:noreply, assign(socket, :selected_listing, listing)}
  end

  @impl true
  def handle_event("close_detail", _params, socket) do
    listings = apply_current_filters(socket)

    {:noreply,
     socket
     |> assign(:selected_listing, nil)
     |> assign(:selected_neighbourhood, nil)
     |> assign(:selected_boundary_name, nil)
     |> assign(:listings, listings)
     |> push_listings(listings)
     |> push_event("highlight_boundary", %{name: nil})}
  end

  @impl true
  def handle_event("boundary_clicked", %{"name" => name}, socket) do
    current_name = socket.assigns.selected_boundary_name

    already_selected? =
      current_name != nil &&
        String.downcase(current_name) == String.downcase(name)

    if already_selected? do
      {:noreply, deselect_boundary(socket)}
    else
      socket =
        socket
        |> assign(:selected_boundary_name, name)
        |> assign(:selected_listing, nil)
        |> push_event("highlight_boundary", %{name: name})

      {:noreply, apply_boundary_selection(socket, name)}
    end
  end

  @impl true
  def handle_event("neighbourhood_search", %{"query" => query}, socket) do
    filtered = filter_boundaries(socket.assigns.boundary_options, query)

    {:noreply,
     socket
     |> assign(:neighbourhood_search, query)
     |> assign(:show_neighbourhood_dropdown, true)
     |> assign(:filtered_boundary_options, group_by_quadrant(filtered))}
  end

  @impl true
  def handle_event("open_neighbourhood_dropdown", _params, socket) do
    filtered =
      filter_boundaries(socket.assigns.boundary_options, socket.assigns.neighbourhood_search)

    {:noreply,
     socket
     |> assign(:show_neighbourhood_dropdown, true)
     |> assign(:filtered_boundary_options, group_by_quadrant(filtered))}
  end

  @impl true
  def handle_event("close_neighbourhood_dropdown", _params, socket) do
    {:noreply,
     socket
     |> assign(:show_neighbourhood_dropdown, false)
     |> assign(:neighbourhood_search, "")}
  end

  @impl true
  def handle_event("select_neighbourhood", %{"name" => name}, socket) do
    socket =
      socket
      |> assign(:neighbourhood_search, "")
      |> assign(:show_neighbourhood_dropdown, false)
      |> assign(:selected_boundary_name, name)
      |> assign(:selected_listing, nil)
      |> push_event("highlight_boundary", %{name: name})
      |> push_event("fly_to_boundary", %{name: name})

    {:noreply, apply_boundary_selection(socket, name)}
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

  defp push_listings(socket, listings) do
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

  defp layer_color("Community Boundaries"), do: "#0088aa"
  defp layer_color("Parks Pathways"), do: "#e67e22"
  defp layer_color("Parks Trails"), do: "#27ae60"
  defp layer_color(_), do: "#666666"

  @impl true
  def render(assigns) do
    ~H"""
    <div class="h-screen flex flex-col">
      <%!-- Top bar --%>
      <div class="bg-gray-900 px-4 flex items-center gap-4 h-12 z-20 shadow-md">
        <%!-- Left: Navigation --%>
        <div class="flex items-center gap-4 shrink-0">
          <.link
            navigate={~p"/"}
            class="text-sm font-bold text-white whitespace-nowrap tracking-tight"
          >
            CalgaryHomeSearch
          </.link>
          <div class="w-px h-5 bg-gray-700"></div>
          <nav class="flex items-center gap-1">
            <span class="text-sm font-medium text-white bg-gray-700 px-2.5 py-1 rounded">Map</span>
            <.link
              navigate={~p"/listings"}
              class="text-sm font-medium text-gray-400 hover:text-white px-2.5 py-1 rounded hover:bg-gray-800 transition-colors"
            >
              Listings
            </.link>
            <.link
              navigate={~p"/neighbourhoods"}
              class="text-sm font-medium text-gray-400 hover:text-white px-2.5 py-1 rounded hover:bg-gray-800 transition-colors"
            >
              Neighbourhoods
            </.link>
          </nav>
        </div>

        <%!-- Neighbourhood selector --%>
        <div class="relative shrink-0" id="neighbourhood-selector">
          <form phx-change="neighbourhood_search" class="relative">
            <svg
              class="absolute left-2 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-gray-500 pointer-events-none"
              fill="none"
              viewBox="0 0 24 24"
              stroke-width="2"
              stroke="currentColor"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M21 21l-5.197-5.197m0 0A7.5 7.5 0 105.196 5.196a7.5 7.5 0 0010.607 10.607z"
              />
            </svg>
            <input
              type="text"
              name="query"
              value={@neighbourhood_search}
              placeholder="Go to neighbourhood..."
              phx-focus="open_neighbourhood_dropdown"
              phx-debounce="150"
              autocomplete="off"
              class="text-xs h-8 pl-7 pr-2 rounded bg-gray-800 border-gray-700 text-gray-200 placeholder-gray-500 focus:border-blue-500 focus:ring-blue-500 w-52"
            />
          </form>

          <%!-- Backdrop to close dropdown on outside click --%>
          <div
            :if={@show_neighbourhood_dropdown}
            class="fixed inset-0 z-30"
            phx-click="close_neighbourhood_dropdown"
          >
          </div>

          <%!-- Dropdown results --%>
          <div
            :if={@show_neighbourhood_dropdown}
            class="absolute top-full left-0 mt-1 w-64 max-h-80 overflow-y-auto bg-gray-800 rounded-lg shadow-xl border border-gray-700 z-40"
          >
            <div
              :if={@filtered_boundary_options == []}
              class="px-3 py-4 text-xs text-gray-500 text-center"
            >
              No neighbourhoods found
            </div>
            <div :for={{quadrant, items} <- @filtered_boundary_options}>
              <div class="px-3 py-1.5 text-[10px] font-semibold text-gray-500 uppercase tracking-wider bg-gray-900/60 sticky top-0">
                {quadrant_label(quadrant)}
              </div>
              <button
                :for={item <- items}
                type="button"
                phx-click="select_neighbourhood"
                phx-value-name={item.name}
                class="w-full text-left px-3 py-1.5 text-xs text-gray-300 hover:bg-gray-700 hover:text-white transition-colors"
              >
                {item.display_name}
              </button>
            </div>
          </div>
        </div>

        <div class="w-px h-5 bg-gray-700 shrink-0"></div>

        <%!-- Center: Filters --%>
        <div class="flex-1 flex items-center justify-center">
          <.form for={@filter_form} phx-change="filter" class="flex items-center gap-2">
            <select
              name="filters[status]"
              class="text-xs h-8 px-2 rounded bg-gray-800 border-gray-700 text-gray-200 focus:border-blue-500 focus:ring-blue-500"
              value={@filter_form[:status].value}
            >
              <option value="">Status</option>
              <option
                :for={s <- Listing.statuses()}
                value={s}
                selected={@filter_form[:status].value == s}
              >
                {String.capitalize(s)}
              </option>
            </select>
            <input
              type="number"
              name="filters[price_min]"
              value={@filter_form[:price_min].value}
              placeholder="Min $"
              class="text-xs h-8 px-2 rounded bg-gray-800 border-gray-700 text-gray-200 placeholder-gray-500 focus:border-blue-500 focus:ring-blue-500 w-24"
            />
            <input
              type="number"
              name="filters[price_max]"
              value={@filter_form[:price_max].value}
              placeholder="Max $"
              class="text-xs h-8 px-2 rounded bg-gray-800 border-gray-700 text-gray-200 placeholder-gray-500 focus:border-blue-500 focus:ring-blue-500 w-24"
            />
            <select
              name="filters[bedrooms_min]"
              class="text-xs h-8 px-2 rounded bg-gray-800 border-gray-700 text-gray-200 focus:border-blue-500 focus:ring-blue-500"
              value={@filter_form[:bedrooms_min].value}
            >
              <option value="">Beds</option>
              <option
                :for={b <- 1..5}
                value={b}
                selected={@filter_form[:bedrooms_min].value == to_string(b)}
              >
                {b}+
              </option>
            </select>
          </.form>
        </div>

        <%!-- Right: Selected community badge --%>
        <div class="shrink-0">
          <span
            :if={@selected_boundary_name}
            class="inline-flex items-center gap-1 bg-orange-500 text-white px-3 py-1 rounded-full text-xs font-semibold shadow-sm"
          >
            {title_case(@selected_boundary_name)}
            <button
              phx-click="close_detail"
              class="ml-1 text-orange-200 hover:text-white transition-colors"
            >
              &times;
            </button>
          </span>
        </div>
      </div>

      <div class="flex-1 relative">
        <div id="map-container" phx-update="ignore" class="w-full h-full">
          <div id="map" phx-hook="MapHook" class="w-full h-full"></div>
        </div>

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
                class="inline-block w-4 h-0.5 rounded flex-shrink-0"
                style="background-color: #27ae60;"
              >
              </span>
              <span class="text-xs text-gray-600">Parks Trails</span>
            </div>
          </div>
        </div>

        <%!-- Listing detail panel --%>
        <div
          :if={@selected_listing}
          id="listing-detail-panel"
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

        <%!-- Neighbourhood detail panel --%>
        <div
          :if={@selected_neighbourhood}
          id="neighbourhood-detail-panel"
          class="absolute bottom-4 left-4 bg-white/95 backdrop-blur-sm rounded-lg shadow-lg p-4 z-10 min-w-[280px] max-w-sm"
        >
          <div class="flex justify-between items-start mb-3">
            <h3 class="font-semibold text-gray-900">
              {@selected_neighbourhood.neighbourhood.name}
            </h3>
            <button phx-click="close_detail" class="text-gray-400 hover:text-gray-600">
              &times;
            </button>
          </div>

          <div class="space-y-3">
            <%!-- Scores --%>
            <div class="grid grid-cols-3 gap-2 text-center">
              <div class="bg-gray-50 rounded p-2">
                <div class={"text-lg font-bold #{score_text_color(@selected_neighbourhood.neighbourhood.walkability_score, 100)}"}>
                  {if @selected_neighbourhood.neighbourhood.walkability_score,
                    do: @selected_neighbourhood.neighbourhood.walkability_score,
                    else: "N/A"}
                </div>
                <div class="text-xs text-gray-500">Walkability</div>
              </div>
              <div class="bg-gray-50 rounded p-2">
                <div class={"text-lg font-bold #{score_text_color(@selected_neighbourhood.neighbourhood.transit_score, 100)}"}>
                  {if @selected_neighbourhood.neighbourhood.transit_score,
                    do: @selected_neighbourhood.neighbourhood.transit_score,
                    else: "N/A"}
                </div>
                <div class="text-xs text-gray-500">Transit</div>
              </div>
              <div class="bg-gray-50 rounded p-2">
                <div class={"text-lg font-bold #{score_text_color(@selected_neighbourhood.neighbourhood.school_rating, 10)}"}>
                  {if @selected_neighbourhood.neighbourhood.school_rating,
                    do: @selected_neighbourhood.neighbourhood.school_rating,
                    else: "N/A"}
                </div>
                <div class="text-xs text-gray-500">Schools</div>
              </div>
            </div>

            <%!-- Stats --%>
            <div class="flex items-center justify-between text-sm border-t border-gray-100 pt-2">
              <span class="text-gray-600">Listings</span>
              <span class="font-medium">{@selected_neighbourhood.listing_count}</span>
            </div>
            <div
              :if={@selected_neighbourhood.avg_price}
              class="flex items-center justify-between text-sm"
            >
              <span class="text-gray-600">Avg price</span>
              <span class="font-medium">${format_number(@selected_neighbourhood.avg_price)}</span>
            </div>

            <%!-- Link to full neighbourhood page --%>
            <.link
              navigate={~p"/neighbourhoods/#{@selected_neighbourhood.neighbourhood.id}"}
              class="block text-center text-sm text-blue-600 hover:text-blue-800 hover:underline pt-1 border-t border-gray-100"
            >
              View full neighbourhood details &rarr;
            </.link>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp deselect_boundary(socket) do
    listings = apply_current_filters(socket)

    socket
    |> assign(:selected_boundary_name, nil)
    |> assign(:selected_neighbourhood, nil)
    |> assign(:selected_listing, nil)
    |> assign(:listings, listings)
    |> push_listings(listings)
    |> push_event("highlight_boundary", %{name: nil})
  end

  defp apply_boundary_selection(socket, name) do
    case Neighbourhoods.get_neighbourhood_by_name(name) do
      nil ->
        listings = apply_current_filters(socket)

        socket
        |> assign(:selected_neighbourhood, nil)
        |> assign(:listings, listings)
        |> push_listings(listings)

      neighbourhood ->
        listing_count = Listings.listing_count_for_neighbourhood(neighbourhood.id)
        avg_price = Listings.average_price_for_neighbourhood(neighbourhood.id)
        filtered = Listings.listings_for_neighbourhood(neighbourhood.id)

        socket
        |> assign(:selected_neighbourhood, %{
          neighbourhood: neighbourhood,
          listing_count: listing_count,
          avg_price: avg_price
        })
        |> push_listings(filtered)
    end
  end

  defp build_boundary_options(layers) do
    community_layer = Enum.find(layers, &(&1.name == "Community Boundaries"))

    if community_layer && community_layer.geojson do
      features = get_in(community_layer.geojson, ["features"]) || []

      features
      |> Enum.map(fn feature ->
        name = get_in(feature, ["properties", "name"]) || ""
        coords = get_in(feature, ["geometry", "coordinates"]) || []
        {lat, lng} = compute_centroid(coords)
        quad = quadrant(lat, lng)
        %{name: name, quadrant: quad, display_name: title_case(name)}
      end)
      |> Enum.filter(&(&1.name != ""))
      |> Enum.sort_by(&{quadrant_order(&1.quadrant), &1.display_name})
    else
      []
    end
  end

  defp compute_centroid(coordinates) do
    points = flatten_coords(coordinates)

    if points != [] do
      {sum_lng, sum_lat, count} =
        Enum.reduce(points, {0.0, 0.0, 0}, fn
          [lng, lat | _], {slng, slat, n} -> {slng + lng, slat + lat, n + 1}
          _, acc -> acc
        end)

      if count > 0, do: {sum_lat / count, sum_lng / count}, else: {0.0, 0.0}
    else
      {0.0, 0.0}
    end
  end

  defp flatten_coords([]), do: []

  defp flatten_coords([[num | _] | _] = coords) when is_number(num), do: coords

  defp flatten_coords(coords) when is_list(coords) do
    Enum.flat_map(coords, &flatten_coords/1)
  end

  defp flatten_coords(_), do: []

  defp quadrant(lat, lng) do
    cond do
      lat >= @calgary_center_lat and lng < @calgary_center_lng -> "NW"
      lat >= @calgary_center_lat and lng >= @calgary_center_lng -> "NE"
      lat < @calgary_center_lat and lng < @calgary_center_lng -> "SW"
      lat < @calgary_center_lat and lng >= @calgary_center_lng -> "SE"
    end
  end

  defp quadrant_order("NW"), do: 0
  defp quadrant_order("NE"), do: 1
  defp quadrant_order("SW"), do: 2
  defp quadrant_order("SE"), do: 3
  defp quadrant_order(_), do: 4

  defp quadrant_label("NW"), do: "Northwest"
  defp quadrant_label("NE"), do: "Northeast"
  defp quadrant_label("SW"), do: "Southwest"
  defp quadrant_label("SE"), do: "Southeast"
  defp quadrant_label(q), do: q

  defp group_by_quadrant(options) do
    options
    |> Enum.group_by(& &1.quadrant)
    |> Enum.sort_by(fn {q, _} -> quadrant_order(q) end)
  end

  defp filter_boundaries(options, ""), do: options

  defp filter_boundaries(options, query) do
    q = String.downcase(query)
    Enum.filter(options, fn opt -> String.contains?(String.downcase(opt.display_name), q) end)
  end

  defp title_case(nil), do: ""

  defp title_case(name) do
    name
    |> String.downcase()
    |> String.split(" ")
    |> Enum.map_join(" ", &String.capitalize/1)
  end

  defp default_filters do
    %{"status" => "", "price_min" => "", "price_max" => "", "bedrooms_min" => ""}
  end

  defp normalize_filters(params) do
    Map.new(~w(status price_min price_max bedrooms_min), fn key ->
      {key, Map.get(params, key, "")}
    end)
  end

  defp apply_current_filters(socket) do
    Listings.list_listings(socket.assigns.filters)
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

  defp score_text_color(nil, _max), do: "text-gray-400"

  defp score_text_color(value, max) do
    percentage = value / max * 100

    cond do
      percentage >= 70 -> "text-green-600"
      percentage >= 40 -> "text-yellow-600"
      true -> "text-red-600"
    end
  end

  defp status_color("active"), do: "bg-green-100 text-green-800"
  defp status_color("watching"), do: "bg-blue-100 text-blue-800"
  defp status_color("offer"), do: "bg-yellow-100 text-yellow-800"
  defp status_color("sold"), do: "bg-gray-100 text-gray-800"
  defp status_color("delisted"), do: "bg-red-100 text-red-800"
  defp status_color("rejected"), do: "bg-orange-100 text-orange-800"
  defp status_color(_), do: "bg-gray-100 text-gray-800"
end
