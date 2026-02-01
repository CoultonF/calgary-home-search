defmodule CalgaryHomeSearchWeb.HealthController do
  use CalgaryHomeSearchWeb, :controller

  def index(conn, _params) do
    case Ecto.Adapters.SQL.query(CalgaryHomeSearch.Repo, "SELECT 1") do
      {:ok, _} ->
        json(conn, %{status: "ok"})

      {:error, _reason} ->
        conn
        |> put_status(503)
        |> json(%{status: "error", message: "database unavailable"})
    end
  end
end
