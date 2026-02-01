defmodule CalgaryHomeSearchWeb.NeighbourhoodLive.Show do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Neighbourhoods

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        {@neighbourhood.name}
        <:subtitle>Neighbourhood details</:subtitle>
        <:actions>
          <.button navigate={~p"/neighbourhoods"}>
            <.icon name="hero-arrow-left" />
          </.button>
          <.button
            variant="primary"
            navigate={~p"/neighbourhoods/#{@neighbourhood}/edit?return_to=show"}
          >
            <.icon name="hero-pencil-square" /> Edit neighbourhood
          </.button>
        </:actions>
      </.header>

      <div id="score-cards" class="grid grid-cols-1 sm:grid-cols-3 gap-4 my-6">
        <.score_card
          label="Walkability"
          value={@neighbourhood.walkability_score}
          max={100}
          icon="hero-map-pin"
        />
        <.score_card
          label="Transit"
          value={@neighbourhood.transit_score}
          max={100}
          icon="hero-truck"
        />
        <.score_card
          label="Schools"
          value={@neighbourhood.school_rating}
          max={10}
          icon="hero-academic-cap"
        />
      </div>

      <.list>
        <:item title="Description">{@neighbourhood.description}</:item>
        <:item title="Avg active listing price">
          {format_price(@computed_avg_price)}
        </:item>
        <:item title="Notes">{@neighbourhood.notes}</:item>
      </.list>

      <div class="mt-8">
        <div class="flex items-center justify-between mb-4">
          <h2 class="text-lg font-semibold">
            Listings <span class="text-base-content/60 font-normal">({length(@listings)})</span>
          </h2>
          <.link
            navigate={~p"/listings?neighbourhood_id=#{@neighbourhood.id}"}
            class="link link-primary text-sm"
          >
            View all listings in this neighbourhood →
          </.link>
        </div>

        <.table
          :if={@listings != []}
          id="neighbourhood-listings"
          rows={@listings}
          row_id={fn listing -> "listing-#{listing.id}" end}
          row_click={fn listing -> JS.navigate(~p"/listings/#{listing}") end}
        >
          <:col :let={listing} label="Address">{listing.address}</:col>
          <:col :let={listing} label="Price">{format_price(listing.price)}</:col>
          <:col :let={listing} label="Bedrooms">{listing.bedrooms}</:col>
          <:col :let={listing} label="Bathrooms">{listing.bathrooms}</:col>
          <:col :let={listing} label="Status">{listing.status}</:col>
        </.table>

        <p :if={@listings == []} class="text-base-content/60 text-sm">
          No listings in this neighbourhood yet.
        </p>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :value, :integer, default: nil
  attr :max, :integer, required: true
  attr :icon, :string, required: true

  defp score_card(assigns) do
    assigns = assign(assigns, :color_class, score_color_class(assigns.value, assigns.max))

    ~H"""
    <div class="card bg-base-100 shadow-sm border border-base-200">
      <div class="card-body items-center text-center p-4">
        <div class={"text-3xl font-bold #{@color_class}"}>
          {if @value, do: @value, else: "N/A"}
        </div>
        <div class="flex items-center gap-1 text-sm text-base-content/70">
          <.icon name={@icon} class="size-4" />
          {@label}
          <span :if={@value} class="text-xs">/ {@max}</span>
        </div>
        <progress
          :if={@value}
          class={"progress w-full #{progress_color_class(@value, @max)}"}
          value={@value}
          max={@max}
        >
        </progress>
        <div :if={!@value} class="text-xs text-base-content/50">No data available</div>
      </div>
    </div>
    """
  end

  defp format_price(nil), do: "N/A"

  defp format_price(price) when is_integer(price) do
    formatted =
      price
      |> Integer.to_string()
      |> String.reverse()
      |> String.replace(~r/.{3}(?=.)/, "\\0,")
      |> String.reverse()

    "$#{formatted}"
  end

  defp score_color_class(nil, _max), do: "text-base-content/40"

  defp score_color_class(value, max) do
    percentage = value / max * 100

    cond do
      percentage >= 70 -> "text-success"
      percentage >= 40 -> "text-warning"
      true -> "text-error"
    end
  end

  defp progress_color_class(value, max) do
    percentage = value / max * 100

    cond do
      percentage >= 70 -> "progress-success"
      percentage >= 40 -> "progress-warning"
      true -> "progress-error"
    end
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    neighbourhood = Neighbourhoods.get_neighbourhood!(id)
    listings = Listings.listings_for_neighbourhood(id)
    computed_avg_price = Listings.average_price_for_neighbourhood(id)

    {:ok,
     socket
     |> assign(:page_title, "Show Neighbourhood")
     |> assign(:neighbourhood, neighbourhood)
     |> assign(:listings, listings)
     |> assign(:computed_avg_price, computed_avg_price)}
  end
end
