defmodule CalgaryHomeSearch.Neighbourhoods do
  @moduledoc """
  The Neighbourhoods context.
  """

  import Ecto.Query, warn: false
  alias CalgaryHomeSearch.Repo

  alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood

  @doc """
  Returns the list of neighbourhoods.

  ## Examples

      iex> list_neighbourhoods()
      [%Neighbourhood{}, ...]

  """
  def list_neighbourhoods do
    Repo.all(Neighbourhood)
  end

  @doc """
  Gets a single neighbourhood.

  Raises `Ecto.NoResultsError` if the Neighbourhood does not exist.

  ## Examples

      iex> get_neighbourhood!(123)
      %Neighbourhood{}

      iex> get_neighbourhood!(456)
      ** (Ecto.NoResultsError)

  """
  def get_neighbourhood!(id), do: Repo.get!(Neighbourhood, id)

  @doc """
  Gets a single neighbourhood by name (case-insensitive).

  Returns nil if no neighbourhood matches.
  """
  def get_neighbourhood_by_name(name) when is_binary(name) do
    downcased = String.downcase(name)

    Repo.one(
      from n in Neighbourhood,
        where: fragment("LOWER(?)", n.name) == ^downcased,
        limit: 1
    )
  end

  def get_neighbourhood_by_name(_), do: nil

  @doc """
  Creates a neighbourhood.

  ## Examples

      iex> create_neighbourhood(%{field: value})
      {:ok, %Neighbourhood{}}

      iex> create_neighbourhood(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_neighbourhood(attrs) do
    %Neighbourhood{}
    |> Neighbourhood.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a neighbourhood.

  ## Examples

      iex> update_neighbourhood(neighbourhood, %{field: new_value})
      {:ok, %Neighbourhood{}}

      iex> update_neighbourhood(neighbourhood, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_neighbourhood(%Neighbourhood{} = neighbourhood, attrs) do
    neighbourhood
    |> Neighbourhood.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a neighbourhood.

  ## Examples

      iex> delete_neighbourhood(neighbourhood)
      {:ok, %Neighbourhood{}}

      iex> delete_neighbourhood(neighbourhood)
      {:error, %Ecto.Changeset{}}

  """
  def delete_neighbourhood(%Neighbourhood{} = neighbourhood) do
    Repo.delete(neighbourhood)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking neighbourhood changes.

  ## Examples

      iex> change_neighbourhood(neighbourhood)
      %Ecto.Changeset{data: %Neighbourhood{}}

  """
  def change_neighbourhood(%Neighbourhood{} = neighbourhood, attrs \\ %{}) do
    Neighbourhood.changeset(neighbourhood, attrs)
  end

  @doc """
  Returns a list of neighbourhoods matching the given IDs.

  ## Examples

      iex> get_neighbourhoods_by_ids(["id1", "id2"])
      [%Neighbourhood{}, %Neighbourhood{}]

  """
  def get_neighbourhoods_by_ids(ids) when is_list(ids) do
    from(n in Neighbourhood, where: n.id in ^ids, order_by: n.name)
    |> Repo.all()
  end
end
