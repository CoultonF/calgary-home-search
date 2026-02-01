defmodule CalgaryHomeSearch.Repo.Migrations.AddMlsIdAndDetailColumnsToListings do
  use Ecto.Migration

  def change do
    alter table(:listings) do
      add :mls_id, :string
      add :property_type, :string
      add :year_built, :integer
      add :lot_size_sqft, :integer
      add :parking_spaces, :integer
      add :property_tax, :integer
      add :days_on_market, :integer
      add :sold_price, :integer
      add :sold_date, :date
      add :original_list_price, :integer
    end

    create unique_index(:listings, [:mls_id], where: "mls_id IS NOT NULL")
  end
end
