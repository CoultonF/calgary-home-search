defmodule CalgaryHomeSearch.NeighbourhoodsTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Neighbourhoods

  describe "neighbourhoods" do
    alias CalgaryHomeSearch.Neighbourhoods.Neighbourhood

    import CalgaryHomeSearch.NeighbourhoodsFixtures

    @invalid_attrs %{name: nil}

    test "list_neighbourhoods/0 returns all neighbourhoods" do
      neighbourhood = neighbourhood_fixture()
      assert Neighbourhoods.list_neighbourhoods() == [neighbourhood]
    end

    test "get_neighbourhood!/1 returns the neighbourhood with given id" do
      neighbourhood = neighbourhood_fixture()
      assert Neighbourhoods.get_neighbourhood!(neighbourhood.id) == neighbourhood
    end

    test "create_neighbourhood/1 with valid data creates a neighbourhood" do
      valid_attrs = %{
        name: "Beltline",
        description: "Downtown neighbourhood",
        walkability_score: 85,
        transit_score: 90,
        school_rating: 6,
        avg_price: 350_000,
        notes: "some notes"
      }

      assert {:ok, %Neighbourhood{} = neighbourhood} =
               Neighbourhoods.create_neighbourhood(valid_attrs)

      assert neighbourhood.name == "Beltline"
      assert neighbourhood.description == "Downtown neighbourhood"
      assert neighbourhood.walkability_score == 85
      assert neighbourhood.transit_score == 90
      assert neighbourhood.school_rating == 6
      assert neighbourhood.avg_price == 350_000
      assert neighbourhood.notes == "some notes"
    end

    test "create_neighbourhood/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Neighbourhoods.create_neighbourhood(@invalid_attrs)
    end

    test "update_neighbourhood/2 with valid data updates the neighbourhood" do
      neighbourhood = neighbourhood_fixture()

      update_attrs = %{
        name: "updated name",
        description: "updated description",
        walkability_score: 70,
        transit_score: 75,
        school_rating: 8,
        avg_price: 500_000,
        notes: "updated notes"
      }

      assert {:ok, %Neighbourhood{} = neighbourhood} =
               Neighbourhoods.update_neighbourhood(neighbourhood, update_attrs)

      assert neighbourhood.name == "updated name"
      assert neighbourhood.description == "updated description"
      assert neighbourhood.walkability_score == 70
      assert neighbourhood.transit_score == 75
      assert neighbourhood.school_rating == 8
      assert neighbourhood.avg_price == 500_000
      assert neighbourhood.notes == "updated notes"
    end

    test "update_neighbourhood/2 with invalid data returns error changeset" do
      neighbourhood = neighbourhood_fixture()

      assert {:error, %Ecto.Changeset{}} =
               Neighbourhoods.update_neighbourhood(neighbourhood, @invalid_attrs)

      assert neighbourhood == Neighbourhoods.get_neighbourhood!(neighbourhood.id)
    end

    test "delete_neighbourhood/1 deletes the neighbourhood" do
      neighbourhood = neighbourhood_fixture()
      assert {:ok, %Neighbourhood{}} = Neighbourhoods.delete_neighbourhood(neighbourhood)

      assert_raise Ecto.NoResultsError, fn ->
        Neighbourhoods.get_neighbourhood!(neighbourhood.id)
      end
    end

    test "change_neighbourhood/1 returns a neighbourhood changeset" do
      neighbourhood = neighbourhood_fixture()
      assert %Ecto.Changeset{} = Neighbourhoods.change_neighbourhood(neighbourhood)
    end
  end
end
