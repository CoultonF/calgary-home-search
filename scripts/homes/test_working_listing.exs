base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

base_headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"}
]

# Get access token
resp = Req.post!("#{base_url}/init/accesstoken/new",
  json: %{},
  headers: base_headers,
  receive_timeout: 15_000
)
access_token = get_in(resp.body, ["data", "access_token"])

auth_headers = [
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"}
  | base_headers
]

# Init app
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

# Get listings
search_body = %{
  "community_id_list" => [],
  "house_type" => ["all"],
  "area" => %{
    "lat_min" => 50.84,
    "lat_max" => 51.21,
    "lng_min" => -114.32,
    "lng_max" => -113.86
  },
  "list_type" => [1],
  "listing_days" => 0,
  "sold_days" => 90,
  "page_num" => 1,
  "page_size" => 200,
  "lang" => "en_US",
  "province" => "AB"
}

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}\n")

# Inspect all results
for {item, idx} <- Enum.with_index(list) do
  IO.puts("--- Item #{idx} ---")
  IO.inspect(item, pretty: true, limit: :infinity)
  IO.puts("")
end

# Collect all IDs
all_ids = Enum.flat_map(list, fn item ->
  cond do
    is_list(item["ids"]) -> item["ids"]
    is_binary(item["ids"]) -> [item["ids"]]
    true -> []
  end
end)
IO.puts("Total IDs: #{length(all_ids)}")
IO.puts("First 10: #{inspect(Enum.take(all_ids, 10))}")

# Now try a narrow bounding box to get individual listings (not clusters)
IO.puts("\n=== Narrow: Downtown Calgary ===")
narrow_body = %{search_body | "area" => %{
  "lat_min" => 51.04,
  "lat_max" => 51.055,
  "lng_min" => -114.08,
  "lng_max" => -114.06
}}

resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: narrow_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
data3 = Map.get(resp3.body, "data", %{})
list3 = Map.get(data3, "list", [])
IO.puts("Results: #{length(list3)}")
for {item, idx} <- Enum.with_index(Enum.take(list3, 5)) do
  IO.puts("\n--- Item #{idx} ---")
  IO.inspect(item, pretty: true, limit: :infinity)
end
