base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

base_headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"}
]

# Step 1: Get access token
IO.puts("=== Step 1: Access Token ===")
resp1 = Req.post!("#{base_url}/init/accesstoken/new",
  json: %{},
  headers: base_headers,
  receive_timeout: 15_000
)
access_token = get_in(resp1.body, ["data", "access_token"])
IO.puts("Token: #{access_token != nil}")

auth_headers = [
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/on/toronto-real-estate/map"}
  | base_headers
]

# Step 2: Init app (this may be needed to establish the session)
IO.puts("\n=== Step 2: Init App ===")
resp2 = Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "ON"},
  headers: auth_headers,
  receive_timeout: 15_000
)
IO.puts("Status: #{resp2.status}")
IO.puts("Body status: #{inspect(Map.get(resp2.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp2.body, "error"))}")
init_data = Map.get(resp2.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(init_data))}")

# Step 3: Get map filters (to understand default params)
IO.puts("\n=== Step 3: Map filters ===")
resp3 = Req.post!("#{base_url}/search/mapsearchv2/mapfilter",
  json: %{"lang" => "en_US", "province" => "ON"},
  headers: auth_headers,
  receive_timeout: 15_000
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
filter_data = Map.get(resp3.body, "data", %{})
IO.puts("Filter keys: #{inspect(Map.keys(filter_data))}")
if Map.has_key?(filter_data, "default_filter") do
  IO.puts("Default filter: #{inspect(filter_data["default_filter"])}")
end

# Step 4: Try listing search with all required data
IO.puts("\n=== Step 4: Toronto listing search ===")

listing_headers = [
  {"Hs-Current-URL", "https://housesigma.com/on/toronto-real-estate/map"}
  | auth_headers
]

search_body = %{
  "community_id_list" => [],
  "house_type" => [],
  "area" => %{
    "lat_min" => 43.63,
    "lat_max" => 43.70,
    "lng_min" => -79.42,
    "lng_max" => -79.35
  },
  "page_num" => 1,
  "page_size" => 200,
  "lang" => "en_US",
  "province" => "ON"
}

resp4 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_body,
  headers: listing_headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp4.status}")
data4 = Map.get(resp4.body, "data", %{})
list4 = Map.get(data4, "list", [])
IO.puts("Results: #{length(list4)}")
IO.puts("Alert: #{inspect(Map.get(data4, "alert_message"))}")

if length(list4) > 0 do
  total = list4 |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings in clusters: #{total}")
else
  IO.puts("Full response body: #{inspect(resp4.body)}")
end
