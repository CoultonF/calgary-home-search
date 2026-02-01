defmodule CalgaryHomeSearch.Repo.Migrations.EnablePostgisAndAddGeometryToNeighbourhoods do
  use Ecto.Migration

  def up do
    execute("CREATE EXTENSION IF NOT EXISTS postgis")

    execute("ALTER TABLE neighbourhoods ADD COLUMN geometry geometry(MultiPolygon, 4326)")

    create index(:neighbourhoods, [:geometry], using: "GIST")
  end

  def down do
    drop index(:neighbourhoods, [:geometry])

    alter table(:neighbourhoods) do
      remove :geometry
    end

    execute("DROP EXTENSION IF EXISTS postgis")
  end
end
