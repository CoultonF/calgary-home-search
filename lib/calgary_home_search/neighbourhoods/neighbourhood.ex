defmodule CalgaryHomeSearch.Neighbourhoods.Neighbourhood do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "neighbourhoods" do
    field :name, :string
    field :description, :string
    field :walkability_score, :integer
    field :transit_score, :integer
    field :school_rating, :integer
    field :avg_price, :integer
    field :notes, :string
    field :geometry, Geo.PostGIS.Geometry

    has_many :listings, CalgaryHomeSearch.Listings.Listing

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(neighbourhood, attrs) do
    neighbourhood
    |> cast(attrs, [
      :name,
      :description,
      :walkability_score,
      :transit_score,
      :school_rating,
      :avg_price,
      :notes,
      :geometry
    ])
    |> validate_required([:name])
    |> unique_constraint(:name)
    |> validate_number(:walkability_score,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:transit_score, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:school_rating, greater_than_or_equal_to: 0, less_than_or_equal_to: 10)
    |> validate_number(:avg_price, greater_than_or_equal_to: 0)
  end
end
