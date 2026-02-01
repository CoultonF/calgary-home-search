defmodule CalgaryHomeSearch.Repo.Migrations.CreatePriceHistories do
  use Ecto.Migration

  def change do
    create table(:price_histories, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :listing_id, references(:listings, type: :binary_id, on_delete: :delete_all),
        null: false

      add :price, :integer, null: false
      add :price_type, :string, null: false
      add :recorded_at, :utc_datetime, null: false
    end

    create index(:price_histories, [:listing_id, :price_type, :recorded_at])
  end
end
