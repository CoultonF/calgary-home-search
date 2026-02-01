defmodule CalgaryHomeSearch.Geo.Layer do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @layer_types ~w(polygon line point)

  schema "geo_layers" do
    field :name, :string
    field :source_url, :string
    field :layer_type, :string
    field :geojson, :map
    field :fetched_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def layer_types, do: @layer_types

  @doc false
  def changeset(layer, attrs) do
    layer
    |> cast(attrs, [:name, :source_url, :layer_type, :geojson, :fetched_at])
    |> validate_required([:name, :source_url, :layer_type])
    |> validate_inclusion(:layer_type, @layer_types)
    |> unique_constraint(:name)
  end
end
