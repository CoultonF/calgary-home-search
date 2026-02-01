defmodule CalgaryHomeSearch.Listings.Listing do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses ~w(active watching offer sold delisted rejected)

  schema "listings" do
    field :address, :string
    field :price, :integer
    field :bedrooms, :integer
    field :bathrooms, :float
    field :sqft, :integer
    field :listing_url, :string
    field :listing_source, :string
    field :status, :string, default: "active"
    field :notes, :string
    field :lat, :float
    field :lng, :float

    belongs_to :neighbourhood, CalgaryHomeSearch.Neighbourhoods.Neighbourhood

    timestamps(type: :utc_datetime)
  end

  def statuses, do: @statuses

  @doc false
  def changeset(listing, attrs) do
    listing
    |> cast(attrs, [
      :address,
      :price,
      :bedrooms,
      :bathrooms,
      :sqft,
      :listing_url,
      :listing_source,
      :status,
      :notes,
      :lat,
      :lng,
      :neighbourhood_id
    ])
    |> validate_required([:address, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:price, greater_than_or_equal_to: 0)
    |> validate_format(:listing_url, ~r/^https?:\/\//, message: "must be a valid URL")
    |> foreign_key_constraint(:neighbourhood_id)
  end
end
