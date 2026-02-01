defmodule CalgaryHomeSearch.Repo.Migrations.AddUniqueIndexToListingsListingUrl do
  use Ecto.Migration

  def change do
    create unique_index(:listings, [:listing_url], where: "listing_url IS NOT NULL")
  end
end
