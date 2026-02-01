defmodule CalgaryHomeSearch.Repo do
  use Ecto.Repo,
    otp_app: :calgary_home_search,
    adapter: Ecto.Adapters.Postgres
end
