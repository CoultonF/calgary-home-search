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
    field :mls_id, :string
    field :property_type, :string
    field :year_built, :integer
    field :lot_size_sqft, :integer
    field :parking_spaces, :integer
    field :property_tax, :integer
    field :days_on_market, :integer
    field :sold_price, :integer
    field :sold_date, :date
    field :original_list_price, :integer

    belongs_to :neighbourhood, CalgaryHomeSearch.Neighbourhoods.Neighbourhood
    has_many :price_histories, CalgaryHomeSearch.Listings.PriceHistory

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
      :neighbourhood_id,
      :mls_id,
      :property_type,
      :year_built,
      :lot_size_sqft,
      :parking_spaces,
      :property_tax,
      :days_on_market,
      :sold_price,
      :sold_date,
      :original_list_price
    ])
    |> validate_required([:address, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:price, greater_than_or_equal_to: 0)
    |> validate_format(:listing_url, ~r/^https?:\/\//, message: "must be a valid URL")
    |> foreign_key_constraint(:neighbourhood_id)
  end
end
