defmodule CalgaryHomeSearch.Listings do
  @moduledoc """
  The Listings context.
  """

  import Ecto.Query, warn: false
  alias CalgaryHomeSearch.Repo

  alias CalgaryHomeSearch.Listings.Listing

  @doc """
  Returns the list of listings.

  ## Examples

      iex> list_listings()
      [%Listing{}, ...]

  """
  def list_listings do
    Repo.all(Listing)
  end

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
  Upserts a listing based on listing_url.

  If a listing with the same listing_url already exists, updates price and status.
  Otherwise, inserts a new listing.

  ## Examples

      iex> upsert_listing(%{listing_url: "https://...", address: "123 Main St", status: "active"})
      {:ok, %Listing{}}

  """
  def upsert_listing(attrs) do
    %Listing{}
    |> Listing.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:price, :status, :updated_at]},
      conflict_target: {:unsafe_fragment, ~s<(listing_url) WHERE listing_url IS NOT NULL>}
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
end
