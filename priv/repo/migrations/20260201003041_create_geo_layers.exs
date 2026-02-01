defmodule CalgaryHomeSearch.Repo.Migrations.CreateGeoLayers do
  use Ecto.Migration

  def change do
    create table(:geo_layers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :source_url, :string, null: false
      add :layer_type, :string, null: false
      add :geojson, :map
      add :fetched_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:geo_layers, [:name])
  end
end
