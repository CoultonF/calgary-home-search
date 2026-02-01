defmodule CalgaryHomeSearchWeb.NeighbourhoodLive.Compare do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Listings
  alias CalgaryHomeSearch.Neighbourhoods

  @max_compare 4

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Compare Neighbourhoods
        <:subtitle>Select 2-4 neighbourhoods to compare side-by-side</:subtitle>
        <:actions>
          <.button navigate={~p"/neighbourhoods"}>
            <.icon name="hero-arrow-left" /> Back to Neighbourhoods
          </.button>
        </:actions>
      </.header>

      <div class="my-6">
        <form phx-change="update_selection" id="compare-form">
          <div class="flex flex-wrap gap-3 items-end">
            <div class="form-control w-full max-w-xs">
              <label class="label" for="add-neighbourhood">
                <span class="label-text">Add neighbourhood</span>
              </label>
              <select
                id="add-neighbourhood"
                name="add_id"
                class="select select-bordered w-full"
                phx-change="add_neighbourhood"
              >
                <option value="">Choose a neighbourhood...</option>
                <option
                  :for={opt <- available_options(@all_neighbourhoods, @selected_ids)}
                  value={opt.id}
                >
                  {opt.name}
                </option>
              </select>
            </div>
            <div :if={@selected_ids != []} class="flex flex-wrap gap-2">
              <div
                :for={n <- @compared_neighbourhoods}
                class="badge badge-lg badge-primary gap-2"
              >
                {n.name}
                <button
                  type="button"
                  phx-click="remove_neighbourhood"
                  phx-value-id={n.id}
                  class="btn btn-ghost btn-xs btn-circle"
                  aria-label={"Remove #{n.name}"}
                >
                  ✕
                </button>
              </div>
            </div>
          </div>
        </form>
      </div>

      <div :if={length(@compared_neighbourhoods) < 2} class="text-base-content/60 text-sm my-8">
        Select at least 2 neighbourhoods to see a comparison.
      </div>

      <div :if={length(@compared_neighbourhoods) >= 2} class="overflow-x-auto my-6">
        <table id="compare-table" class="table table-zebra w-full">
          <thead>
            <tr>
              <th class="bg-base-200">Metric</th>
              <th :for={n <- @compared_neighbourhoods} class="bg-base-200 text-center">
                <.link navigate={~p"/neighbourhoods/#{n}"} class="link link-primary">
                  {n.name}
                </.link>
              </th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td class="font-medium">Walkability Score</td>
              <td :for={n <- @compared_neighbourhoods} class="text-center">
                <span class={score_text_color(n.walkability_score, 100)}>
                  {n.walkability_score || "N/A"}
                </span>
                <span :if={n.walkability_score} class="text-xs text-base-content/50">/ 100</span>
              </td>
            </tr>
            <tr>
              <td class="font-medium">Transit Score</td>
              <td :for={n <- @compared_neighbourhoods} class="text-center">
                <span class={score_text_color(n.transit_score, 100)}>
                  {n.transit_score || "N/A"}
                </span>
                <span :if={n.transit_score} class="text-xs text-base-content/50">/ 100</span>
              </td>
            </tr>
            <tr>
              <td class="font-medium">School Rating</td>
              <td :for={n <- @compared_neighbourhoods} class="text-center">
                <span class={score_text_color(n.school_rating, 10)}>
                  {n.school_rating || "N/A"}
                </span>
                <span :if={n.school_rating} class="text-xs text-base-content/50">/ 10</span>
              </td>
            </tr>
            <tr>
              <td class="font-medium">Avg Active Price</td>
              <td :for={n <- @compared_neighbourhoods} class="text-center">
                {format_price(@stats[n.id][:avg_price])}
              </td>
            </tr>
            <tr>
              <td class="font-medium">Listing Count</td>
              <td :for={n <- @compared_neighbourhoods} class="text-center">
                {@stats[n.id][:listing_count]}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    all_neighbourhoods =
      Neighbourhoods.list_neighbourhoods()
      |> Enum.sort_by(& &1.name)

    {:ok,
     socket
     |> assign(:page_title, "Compare Neighbourhoods")
     |> assign(:all_neighbourhoods, all_neighbourhoods)
     |> assign(:selected_ids, [])
     |> assign(:compared_neighbourhoods, [])
     |> assign(:stats, %{})}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    ids =
      case params["ids"] do
        nil -> []
        "" -> []
        ids_str -> String.split(ids_str, ",", trim: true)
      end
      |> Enum.take(@max_compare)

    {:noreply, load_comparison(socket, ids)}
  end

  @impl true
  def handle_event("add_neighbourhood", %{"add_id" => ""}, socket), do: {:noreply, socket}

  def handle_event("add_neighbourhood", %{"add_id" => id}, socket) do
    current = socket.assigns.selected_ids

    if id in current or length(current) >= @max_compare do
      {:noreply, socket}
    else
      new_ids = current ++ [id]
      {:noreply, push_patch(socket, to: compare_path(new_ids))}
    end
  end

  def handle_event("remove_neighbourhood", %{"id" => id}, socket) do
    new_ids = Enum.reject(socket.assigns.selected_ids, &(&1 == id))
    {:noreply, push_patch(socket, to: compare_path(new_ids))}
  end

  def handle_event("update_selection", _params, socket), do: {:noreply, socket}

  defp load_comparison(socket, ids) do
    neighbourhoods = Neighbourhoods.get_neighbourhoods_by_ids(ids)

    stats =
      Map.new(neighbourhoods, fn n ->
        {n.id,
         %{
           avg_price: Listings.average_price_for_neighbourhood(n.id),
           listing_count: Listings.listing_count_for_neighbourhood(n.id)
         }}
      end)

    socket
    |> assign(:selected_ids, ids)
    |> assign(:compared_neighbourhoods, neighbourhoods)
    |> assign(:stats, stats)
  end

  defp compare_path([]), do: ~p"/neighbourhoods/compare"

  defp compare_path(ids) do
    ~p"/neighbourhoods/compare?#{%{ids: Enum.join(ids, ",")}}"
  end

  defp available_options(all, selected_ids) do
    Enum.reject(all, fn n -> n.id in selected_ids end)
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

  defp score_text_color(nil, _max), do: "text-base-content/40"

  defp score_text_color(value, max) do
    percentage = value / max * 100

    cond do
      percentage >= 70 -> "text-success font-bold"
      percentage >= 40 -> "text-warning font-bold"
      true -> "text-error font-bold"
    end
  end
end
