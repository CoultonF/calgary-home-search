defmodule CalgaryHomeSearchWeb.NeighbourhoodLive.Index do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Neighbourhoods

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Listing Neighbourhoods
        <:actions>
          <.button navigate={~p"/neighbourhoods/compare"}>
            <.icon name="hero-scale" /> Compare
          </.button>
          <.button variant="primary" navigate={~p"/neighbourhoods/new"}>
            <.icon name="hero-plus" /> New Neighbourhood
          </.button>
        </:actions>
      </.header>

      <.table
        id="neighbourhoods"
        rows={@streams.neighbourhoods}
        row_click={fn {_id, neighbourhood} -> JS.navigate(~p"/neighbourhoods/#{neighbourhood}") end}
      >
        <:col :let={{_id, neighbourhood}} label="Name">{neighbourhood.name}</:col>
        <:col :let={{_id, neighbourhood}} label="Description">{neighbourhood.description}</:col>
        <:col :let={{_id, neighbourhood}} label="Walkability score">
          {neighbourhood.walkability_score}
        </:col>
        <:col :let={{_id, neighbourhood}} label="Transit score">{neighbourhood.transit_score}</:col>
        <:col :let={{_id, neighbourhood}} label="School rating">{neighbourhood.school_rating}</:col>
        <:col :let={{_id, neighbourhood}} label="Avg price">{neighbourhood.avg_price}</:col>
        <:col :let={{_id, neighbourhood}} label="Notes">{neighbourhood.notes}</:col>
        <:action :let={{_id, neighbourhood}}>
          <div class="sr-only">
            <.link navigate={~p"/neighbourhoods/#{neighbourhood}"}>Show</.link>
          </div>
          <.link navigate={~p"/neighbourhoods/#{neighbourhood}/edit"}>Edit</.link>
        </:action>
        <:action :let={{id, neighbourhood}}>
          <.link
            phx-click={JS.push("delete", value: %{id: neighbourhood.id}) |> hide("##{id}")}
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
    {:ok,
     socket
     |> assign(:page_title, "Listing Neighbourhoods")
     |> stream(:neighbourhoods, list_neighbourhoods())}
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    neighbourhood = Neighbourhoods.get_neighbourhood!(id)
    {:ok, _} = Neighbourhoods.delete_neighbourhood(neighbourhood)

    {:noreply, stream_delete(socket, :neighbourhoods, neighbourhood)}
  end

  defp list_neighbourhoods() do
    Neighbourhoods.list_neighbourhoods()
  end
end
