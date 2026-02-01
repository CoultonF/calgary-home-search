defmodule CalgaryHomeSearch.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      CalgaryHomeSearchWeb.Telemetry,
      CalgaryHomeSearch.Repo,
      {DNSCluster,
       query: Application.get_env(:calgary_home_search, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: CalgaryHomeSearch.PubSub},
      {Oban, Application.fetch_env!(:calgary_home_search, Oban)},
      # Enqueue data sync jobs if tables are empty on first boot
      CalgaryHomeSearch.Startup,
      # Start to serve requests, typically the last entry
      CalgaryHomeSearchWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: CalgaryHomeSearch.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CalgaryHomeSearchWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
