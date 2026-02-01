defmodule CalgaryHomeSearchWeb.NeighbourhoodLiveTest do
  use CalgaryHomeSearchWeb.ConnCase

  import Phoenix.LiveViewTest
  import CalgaryHomeSearch.NeighbourhoodsFixtures

  @create_attrs %{
    name: "some name",
    description: "some description",
    walkability_score: 85,
    transit_score: 90,
    school_rating: 7,
    avg_price: 450_000,
    notes: "some notes"
  }
  @update_attrs %{
    name: "some updated name",
    description: "some updated description",
    walkability_score: 70,
    transit_score: 75,
    school_rating: 8,
    avg_price: 500_000,
    notes: "some updated notes"
  }
  @invalid_attrs %{name: nil}
  defp create_neighbourhood(_) do
    neighbourhood = neighbourhood_fixture()

    %{neighbourhood: neighbourhood}
  end

  describe "Index" do
    setup [:create_neighbourhood]

    test "lists all neighbourhoods", %{conn: conn, neighbourhood: neighbourhood} do
      {:ok, _index_live, html} = live(conn, ~p"/neighbourhoods")

      assert html =~ "Listing Neighbourhoods"
      assert html =~ neighbourhood.name
    end

    test "saves new neighbourhood", %{conn: conn} do
      {:ok, index_live, _html} = live(conn, ~p"/neighbourhoods")

      assert {:ok, form_live, _} =
               index_live
               |> element("a", "New Neighbourhood")
               |> render_click()
               |> follow_redirect(conn, ~p"/neighbourhoods/new")

      assert render(form_live) =~ "New Neighbourhood"

      assert form_live
             |> form("#neighbourhood-form", neighbourhood: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, index_live, _html} =
               form_live
               |> form("#neighbourhood-form", neighbourhood: @create_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/neighbourhoods")

      html = render(index_live)
      assert html =~ "Neighbourhood created successfully"
      assert html =~ "some name"
    end

    test "updates neighbourhood in listing", %{conn: conn, neighbourhood: neighbourhood} do
      {:ok, index_live, _html} = live(conn, ~p"/neighbourhoods")

      assert {:ok, form_live, _html} =
               index_live
               |> element("#neighbourhoods-#{neighbourhood.id} a", "Edit")
               |> render_click()
               |> follow_redirect(conn, ~p"/neighbourhoods/#{neighbourhood}/edit")

      assert render(form_live) =~ "Edit Neighbourhood"

      assert form_live
             |> form("#neighbourhood-form", neighbourhood: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, index_live, _html} =
               form_live
               |> form("#neighbourhood-form", neighbourhood: @update_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/neighbourhoods")

      html = render(index_live)
      assert html =~ "Neighbourhood updated successfully"
      assert html =~ "some updated name"
    end

    test "deletes neighbourhood in listing", %{conn: conn, neighbourhood: neighbourhood} do
      {:ok, index_live, _html} = live(conn, ~p"/neighbourhoods")

      assert index_live
             |> element("#neighbourhoods-#{neighbourhood.id} a", "Delete")
             |> render_click()

      refute has_element?(index_live, "#neighbourhoods-#{neighbourhood.id}")
    end
  end

  describe "Show" do
    setup [:create_neighbourhood]

    test "displays neighbourhood", %{conn: conn, neighbourhood: neighbourhood} do
      {:ok, _show_live, html} = live(conn, ~p"/neighbourhoods/#{neighbourhood}")

      assert html =~ "Show Neighbourhood"
      assert html =~ neighbourhood.name
    end

    test "updates neighbourhood and returns to show", %{conn: conn, neighbourhood: neighbourhood} do
      {:ok, show_live, _html} = live(conn, ~p"/neighbourhoods/#{neighbourhood}")

      assert {:ok, form_live, _} =
               show_live
               |> element("a", "Edit")
               |> render_click()
               |> follow_redirect(conn, ~p"/neighbourhoods/#{neighbourhood}/edit?return_to=show")

      assert render(form_live) =~ "Edit Neighbourhood"

      assert form_live
             |> form("#neighbourhood-form", neighbourhood: @invalid_attrs)
             |> render_change() =~ "can&#39;t be blank"

      assert {:ok, show_live, _html} =
               form_live
               |> form("#neighbourhood-form", neighbourhood: @update_attrs)
               |> render_submit()
               |> follow_redirect(conn, ~p"/neighbourhoods/#{neighbourhood}")

      html = render(show_live)
      assert html =~ "Neighbourhood updated successfully"
      assert html =~ "some updated name"
    end
  end
end
