defmodule CalgaryHomeSearch.Listings do
  @moduledoc """
  The Listings context.
  """

  import Ecto.Query, warn: false
  alias CalgaryHomeSearch.Repo

  alias CalgaryHomeSearch.Listings.Listing
  alias CalgaryHomeSearch.Listings.PriceHistory

  @doc """
  Returns the list of listings, optionally filtered by the given params.

  ## Examples

      iex> list_listings()
      [%Listing{}, ...]

      iex> list_listings(%{"status" => "active", "price_min" => "300000"})
      [%Listing{}, ...]

  """
  def list_listings(filters \\ %{})

  def list_listings(filters) when is_map(filters) do
    Listing
    |> apply_filters(filters)
    |> apply_sort(filters)
    |> Repo.all()
  end

  defp apply_filters(query, filters) do
    query
    |> filter_by_status(filters)
    |> filter_by_price_min(filters)
    |> filter_by_price_max(filters)
    |> filter_by_bedrooms_min(filters)
    |> filter_by_neighbourhood(filters)
    |> filter_by_address(filters)
  end

  defp filter_by_status(query, %{"status" => status}) when status != "" do
    from l in query, where: l.status == ^status
  end

  defp filter_by_status(query, _), do: query

  defp filter_by_price_min(query, %{"price_min" => price_min}) when price_min != "" do
    case Integer.parse(price_min) do
      {min, _} -> from l in query, where: l.price >= ^min
      :error -> query
    end
  end

  defp filter_by_price_min(query, _), do: query

  defp filter_by_price_max(query, %{"price_max" => price_max}) when price_max != "" do
    case Integer.parse(price_max) do
      {max, _} -> from l in query, where: l.price <= ^max
      :error -> query
    end
  end

  defp filter_by_price_max(query, _), do: query

  defp filter_by_bedrooms_min(query, %{"bedrooms_min" => bedrooms_min})
       when bedrooms_min != "" do
    case Integer.parse(bedrooms_min) do
      {min, _} -> from l in query, where: l.bedrooms >= ^min
      :error -> query
    end
  end

  defp filter_by_bedrooms_min(query, _), do: query

  defp filter_by_neighbourhood(query, %{"neighbourhood_id" => neighbourhood_id})
       when neighbourhood_id != "" do
    from l in query, where: l.neighbourhood_id == ^neighbourhood_id
  end

  defp filter_by_neighbourhood(query, _), do: query

  defp filter_by_address(query, %{"address" => address}) when address != "" do
    pattern = "%" <> address <> "%"
    from l in query, where: ilike(l.address, ^pattern)
  end

  defp filter_by_address(query, _), do: query

  defp apply_sort(query, %{"sort" => "price_asc"}) do
    from l in query, order_by: [asc_nulls_last: l.price]
  end

  defp apply_sort(query, %{"sort" => "price_desc"}) do
    from l in query, order_by: [desc_nulls_last: l.price]
  end

  defp apply_sort(query, %{"sort" => "newest"}) do
    from l in query, order_by: [desc: l.inserted_at]
  end

  defp apply_sort(query, _), do: query

  @doc """
  Gets a single listing.

  Raises `Ecto.NoResultsError` if the Listing does not exist.

  ## Examples

      iex> get_listing!(123)
      %Listing{}

      iex> get_listing!(456)
      ** (Ecto.NoResultsError)

  """
  def get_listing!(id), do: Repo.get!(Listing, id)

  @doc """
  Creates a listing.

  ## Examples

      iex> create_listing(%{field: value})
      {:ok, %Listing{}}

      iex> create_listing(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_listing(attrs) do
    %Listing{}
    |> Listing.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Upserts a listing based on mls_id.

  If a listing with the same mls_id already exists, updates all data fields.
  Otherwise, inserts a new listing.

  ## Examples

      iex> upsert_listing(%{mls_id: "A2098765", address: "123 Main St", status: "active"})
      {:ok, %Listing{}}

  """
  def upsert_listing(attrs) do
    %Listing{}
    |> Listing.changeset(attrs)
    |> Repo.insert(
      on_conflict:
        {:replace,
         [
           :price,
           :status,
           :lat,
           :lng,
           :bedrooms,
           :bathrooms,
           :sqft,
           :property_type,
           :year_built,
           :lot_size_sqft,
           :parking_spaces,
           :property_tax,
           :days_on_market,
           :sold_price,
           :sold_date,
           :original_list_price,
           :listing_url,
           :listing_source,
           :updated_at
         ]},
      conflict_target: {:unsafe_fragment, ~s<(mls_id) WHERE mls_id IS NOT NULL>}
    )
  end

  @doc """
  Updates a listing.

  ## Examples

      iex> update_listing(listing, %{field: new_value})
      {:ok, %Listing{}}

      iex> update_listing(listing, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_listing(%Listing{} = listing, attrs) do
    listing
    |> Listing.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a listing.

  ## Examples

      iex> delete_listing(listing)
      {:ok, %Listing{}}

      iex> delete_listing(listing)
      {:error, %Ecto.Changeset{}}

  """
  def delete_listing(%Listing{} = listing) do
    Repo.delete(listing)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking listing changes.

  ## Examples

      iex> change_listing(listing)
      %Ecto.Changeset{data: %Listing{}}

  """
  def change_listing(%Listing{} = listing, attrs \\ %{}) do
    Listing.changeset(listing, attrs)
  end

  @doc """
  Returns the average price of active listings for a given neighbourhood.

  Returns nil if there are no active listings with a price.
  """
  def average_price_for_neighbourhood(neighbourhood_id) do
    Listing
    |> where([l], l.neighbourhood_id == ^neighbourhood_id and l.status == "active")
    |> where([l], not is_nil(l.price))
    |> Repo.aggregate(:avg, :price)
    |> case do
      nil -> nil
      %Decimal{} = avg -> avg |> Decimal.round(0) |> Decimal.to_integer()
      avg -> round(avg)
    end
  end

  @doc """
  Returns listings belonging to a given neighbourhood.
  """
  def listings_for_neighbourhood(neighbourhood_id) do
    Listing
    |> where([l], l.neighbourhood_id == ^neighbourhood_id)
    |> order_by([l], desc: l.inserted_at)
    |> Repo.all()
  end

  @doc """
  Returns the count of listings for a given neighbourhood.
  """
  def listing_count_for_neighbourhood(neighbourhood_id) do
    Listing
    |> where([l], l.neighbourhood_id == ^neighbourhood_id)
    |> Repo.aggregate(:count)
  end

  @doc """
  Assigns a listing to a neighbourhood based on its lat/lng using PostGIS ST_Contains.

  Takes a listing struct with lat and lng set. Runs a spatial query against all
  neighbourhood geometries and updates the listing's neighbourhood_id if a match
  is found. Returns {:ok, listing} on success or {:ok, :no_match} if the point
  falls outside all neighbourhood boundaries.

  Listings without lat/lng are skipped with {:ok, :skipped}.
  """
  def assign_neighbourhood(%Listing{lat: lat, lng: lng} = listing)
      when is_number(lat) and is_number(lng) do
    alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood

    neighbourhood_id =
      Neighbourhood
      |> where(
        [n],
        fragment(
          "ST_Contains(?, ST_SetSRID(ST_MakePoint(?, ?), 4326))",
          n.geometry,
          ^lng,
          ^lat
        )
      )
      |> select([n], n.id)
      |> limit(1)
      |> Repo.one()

    case neighbourhood_id do
      nil ->
        {:ok, :no_match}

      id ->
        listing
        |> Listing.changeset(%{neighbourhood_id: id})
        |> Repo.update()
    end
  end

  def assign_neighbourhood(%Listing{}), do: {:ok, :skipped}

  @doc """
  Batch-assigns all listings that have lat/lng but no neighbourhood_id.

  Uses a single efficient SQL UPDATE with a subquery to match listings to
  neighbourhoods using PostGIS ST_Contains. Returns the number of listings
  updated.
  """
  def assign_all_neighbourhoods do
    {count, _} =
      Repo.query!(
        """
        UPDATE listings
        SET neighbourhood_id = subquery.neighbourhood_id,
            updated_at = NOW()
        FROM (
          SELECT l.id AS listing_id, n.id AS neighbourhood_id
          FROM listings l
          INNER JOIN neighbourhoods n
            ON ST_Contains(n.geometry, ST_SetSRID(ST_MakePoint(l.lng, l.lat), 4326))
          WHERE l.lat IS NOT NULL
            AND l.lng IS NOT NULL
            AND l.neighbourhood_id IS NULL
        ) AS subquery
        WHERE listings.id = subquery.listing_id
        """,
        []
      )
      |> then(fn %{num_rows: num_rows} -> {num_rows, nil} end)

    {:ok, count}
  end

  @doc """
  Records a price history entry only if the price has changed.

  Looks up the most recent PriceHistory entry for the given listing_id and
  price_type. If no previous entry exists or the price differs, inserts a new
  entry. Otherwise returns `{:ok, :no_change}`.

  ## Examples

      iex> record_price_change(listing_id, 500_000, "list")
      {:ok, %PriceHistory{}}

      iex> record_price_change(listing_id, 500_000, "list")
      {:ok, :no_change}

  """
  def record_price_change(listing_id, price, price_type) do
    last_price =
      PriceHistory
      |> where([ph], ph.listing_id == ^listing_id and ph.price_type == ^price_type)
      |> order_by([ph], desc: ph.recorded_at)
      |> limit(1)
      |> select([ph], ph.price)
      |> Repo.one()

    if last_price == price do
      {:ok, :no_change}
    else
      %PriceHistory{}
      |> PriceHistory.changeset(%{
        listing_id: listing_id,
        price: price,
        price_type: price_type,
        recorded_at: DateTime.utc_now() |> DateTime.truncate(:second)
      })
      |> Repo.insert()
    end
  end
end
