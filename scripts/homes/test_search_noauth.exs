base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

# Step 1: Get access token
resp = Req.post!("#{base_url}/init/accesstoken/new",
  json: %{},
  headers: [
    {"user-agent", user_agent},
    {"origin", "https://housesigma.com"},
    {"referer", "https://housesigma.com/"},
    {"HS-Client-Type", "desktop_v7"},
    {"HS-Client-Version", "7.21.152"}
  ],
  receive_timeout: 15_000
)

access_token = get_in(resp.body, ["data", "access_token"])
IO.puts("Got access token: #{access_token != nil}")

# Step 2: Try search with access token only (no login)
headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"}
]

# Try the listing search used by mapsearch
search_body = %{
  "community_id_list" => [],
  "house_type" => [],
  "area" => %{
    "lat_min" => 50.84,
    "lat_max" => 51.21,
    "lng_min" => -114.32,
    "lng_max" => -113.86
  },
  "page_num" => 1,
  "page_size" => 5,
  "lang" => "en_US",
  "province" => "AB"
}

IO.puts("\n=== mapsearchv3/list (for-sale) ===")
resp2 = Req.post!("#{base_url}/search/mapsearchv3/list",
  json: search_body,
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.status}")
IO.puts("Body status: #{inspect(Map.get(resp2.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp2.body, "error"))}")
data = Map.get(resp2.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data))}")
if Map.has_key?(data, "list") do
  list = Map.get(data, "list", [])
  IO.puts("Count: #{length(list)}")
  if length(list) > 0 do
    first = hd(list)
    IO.puts("First keys: #{inspect(Map.keys(first))}")
    IO.puts("First: #{inspect(Map.take(first, ["address", "list_price", "lat", "lng", "id_listing", "bedroom", "bathroom", "house_area"]))}")
  end
end

# Try with listing endpoint
IO.puts("\n=== mapsearchv3/listing (map pins) ===")
resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_body,
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp3.body, "error"))}")
data3 = Map.get(resp3.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data3))}")
if is_list(Map.get(data3, "list")) do
  list = Map.get(data3, "list", [])
  IO.puts("Count: #{length(list)}")
  if length(list) > 0 do
    first = hd(list)
    IO.puts("First keys: #{inspect(Map.keys(first))}")
  end
end
