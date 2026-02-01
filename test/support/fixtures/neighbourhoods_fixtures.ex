defmodule CalgaryHomeSearch.NeighbourhoodsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `CalgaryHomeSearch.Neighbourhoods` context.
  """

  @doc """
  Generate a neighbourhood.
  """
  def neighbourhood_fixture(attrs \\ %{}) do
    {:ok, neighbourhood} =
      attrs
      |> Enum.into(%{
        avg_price: 450_000,
        description: "some description",
        name: "some name #{System.unique_integer([:positive])}",
        notes: "some notes",
        school_rating: 7,
        transit_score: 65,
        walkability_score: 72
      })
      |> CalgaryHomeSearch.Neighbourhoods.create_neighbourhood()

    neighbourhood
  end
end
