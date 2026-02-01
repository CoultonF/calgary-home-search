defmodule CalgaryHomeSearchWeb.PageController do
  use CalgaryHomeSearchWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
