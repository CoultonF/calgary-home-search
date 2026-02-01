defmodule CalgaryHomeSearch.Repo.Migrations.CreateNeighbourhoods do
  use Ecto.Migration

  def change do
    create table(:neighbourhoods, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :description, :text
      add :walkability_score, :integer
      add :transit_score, :integer
      add :school_rating, :integer
      add :avg_price, :integer
      add :notes, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:neighbourhoods, [:name])
  end
end
