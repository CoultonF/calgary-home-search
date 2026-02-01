defmodule CalgaryHomeSearchWeb.NeighbourhoodLive.Form do
  use CalgaryHomeSearchWeb, :live_view

  alias CalgaryHomeSearch.Neighbourhoods
  alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        {@page_title}
        <:subtitle>Use this form to manage neighbourhood records in your database.</:subtitle>
      </.header>

      <.form for={@form} id="neighbourhood-form" phx-change="validate" phx-submit="save">
        <.input field={@form[:name]} type="text" label="Name" />
        <.input field={@form[:description]} type="textarea" label="Description" />
        <.input field={@form[:walkability_score]} type="number" label="Walkability score" />
        <.input field={@form[:transit_score]} type="number" label="Transit score" />
        <.input field={@form[:school_rating]} type="number" label="School rating" />
        <.input field={@form[:avg_price]} type="number" label="Avg price" />
        <.input field={@form[:notes]} type="textarea" label="Notes" />
        <footer>
          <.button phx-disable-with="Saving..." variant="primary">Save Neighbourhood</.button>
          <.button navigate={return_path(@return_to, @neighbourhood)}>Cancel</.button>
        </footer>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:return_to, return_to(params["return_to"]))
     |> apply_action(socket.assigns.live_action, params)}
  end

  defp return_to("show"), do: "show"
  defp return_to(_), do: "index"

  defp apply_action(socket, :edit, %{"id" => id}) do
    neighbourhood = Neighbourhoods.get_neighbourhood!(id)

    socket
    |> assign(:page_title, "Edit Neighbourhood")
    |> assign(:neighbourhood, neighbourhood)
    |> assign(:form, to_form(Neighbourhoods.change_neighbourhood(neighbourhood)))
  end

  defp apply_action(socket, :new, _params) do
    neighbourhood = %Neighbourhood{}

    socket
    |> assign(:page_title, "New Neighbourhood")
    |> assign(:neighbourhood, neighbourhood)
    |> assign(:form, to_form(Neighbourhoods.change_neighbourhood(neighbourhood)))
  end

  @impl true
  def handle_event("validate", %{"neighbourhood" => neighbourhood_params}, socket) do
    changeset =
      Neighbourhoods.change_neighbourhood(socket.assigns.neighbourhood, neighbourhood_params)

    {:noreply, assign(socket, form: to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"neighbourhood" => neighbourhood_params}, socket) do
    save_neighbourhood(socket, socket.assigns.live_action, neighbourhood_params)
  end

  defp save_neighbourhood(socket, :edit, neighbourhood_params) do
    case Neighbourhoods.update_neighbourhood(socket.assigns.neighbourhood, neighbourhood_params) do
      {:ok, neighbourhood} ->
        {:noreply,
         socket
         |> put_flash(:info, "Neighbourhood updated successfully")
         |> push_navigate(to: return_path(socket.assigns.return_to, neighbourhood))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp save_neighbourhood(socket, :new, neighbourhood_params) do
    case Neighbourhoods.create_neighbourhood(neighbourhood_params) do
      {:ok, neighbourhood} ->
        {:noreply,
         socket
         |> put_flash(:info, "Neighbourhood created successfully")
         |> push_navigate(to: return_path(socket.assigns.return_to, neighbourhood))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp return_path("index", _neighbourhood), do: ~p"/neighbourhoods"
  defp return_path("show", neighbourhood), do: ~p"/neighbourhoods/#{neighbourhood}"
end
