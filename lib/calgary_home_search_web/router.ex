defmodule CalgaryHomeSearchWeb.Router do
  use CalgaryHomeSearchWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CalgaryHomeSearchWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", CalgaryHomeSearchWeb do
    pipe_through :api

    get "/health", HealthController, :index
  end

  scope "/", CalgaryHomeSearchWeb do
    pipe_through :browser

    live "/", MapLive, :index

    live "/listings", ListingLive.Index, :index
    live "/listings/new", ListingLive.Form, :new
    live "/listings/:id", ListingLive.Show, :show
    live "/listings/:id/edit", ListingLive.Form, :edit

    live "/neighbourhoods", NeighbourhoodLive.Index, :index
    live "/neighbourhoods/new", NeighbourhoodLive.Form, :new
    live "/neighbourhoods/compare", NeighbourhoodLive.Compare, :compare
    live "/neighbourhoods/:id", NeighbourhoodLive.Show, :show
    live "/neighbourhoods/:id/edit", NeighbourhoodLive.Form, :edit
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:calgary_home_search, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CalgaryHomeSearchWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
