defmodule CalgaryHomeSearch.Listings.PriceHistory do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "price_histories" do
    field :price, :integer
    field :price_type, :string
    field :recorded_at, :utc_datetime

    belongs_to :listing, CalgaryHomeSearch.Listings.Listing
  end

  @doc false
  def changeset(price_history, attrs) do
    price_history
    |> cast(attrs, [:listing_id, :price, :price_type, :recorded_at])
    |> validate_required([:listing_id, :price, :price_type, :recorded_at])
    |> validate_inclusion(:price_type, ~w(list sold))
    |> foreign_key_constraint(:listing_id)
  end
end
