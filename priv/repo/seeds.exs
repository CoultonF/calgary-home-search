# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     CalgaryHomeSearch.Repo.insert!(%CalgaryHomeSearch.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

# Sync geo layers from Calgary Open Data
alias CalgaryHomeSearch.Scrapers.Workers.SyncGeoLayers
SyncGeoLayers.sync_all()
