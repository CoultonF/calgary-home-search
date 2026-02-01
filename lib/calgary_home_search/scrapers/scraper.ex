defmodule CalgaryHomeSearch.Scrapers.Scraper do
  @moduledoc """
  Behaviour definition for listing scrapers.

  Each scraper adapter (e.g., Realtor.ca, HouseSigma) implements this behaviour
  to provide a consistent interface for fetching and parsing listings.
  """

  @type listing_params :: map()

  @doc """
  Fetch raw listing data from the source.
  Returns a list of raw data maps or an error.
  """
  @callback fetch_listings(opts :: keyword()) :: {:ok, [map()]} | {:error, term()}

  @doc """
  Parse a raw data map into listing params suitable for creating a Listing changeset.
  """
  @callback parse_listing(raw :: map()) :: {:ok, listing_params()} | {:error, term()}
end
