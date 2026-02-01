defmodule CalgaryHomeSearch.Repo.Migrations.CreateListings do
  use Ecto.Migration

  def change do
    create table(:listings, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :address, :string, null: false
      add :price, :integer
      add :bedrooms, :integer
      add :bathrooms, :float
      add :sqft, :integer
      add :listing_url, :string
      add :listing_source, :string
      add :status, :string, null: false, default: "active"
      add :notes, :text
      add :lat, :float
      add :lng, :float
      add :neighbourhood_id, references(:neighbourhoods, on_delete: :nothing, type: :binary_id)

      timestamps(type: :utc_datetime)
    end

    create index(:listings, [:neighbourhood_id])
    create index(:listings, [:status])
    create index(:listings, [:price])
  end
end
