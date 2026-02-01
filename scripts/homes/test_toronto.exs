base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"

# Get access token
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

headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"}
]

# Test 1: Toronto area (where HouseSigma has most data)
IO.puts("=== Toronto area ===")
resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: %{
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
  },
  headers: headers,
  receive_timeout: 30_000
)
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}")
if length(list) > 0 do
  total = list |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings in clusters: #{total}")
  first = hd(list)
  IO.puts("First location: #{inspect(first["location"])}")
end

# Test 2: Calgary with province
IO.puts("\n=== Calgary with province=AB ===")
resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: %{
    "community_id_list" => [],
    "house_type" => [],
    "area" => %{
      "lat_min" => 50.84,
      "lat_max" => 51.21,
      "lng_min" => -114.32,
      "lng_max" => -113.86
    },
    "page_num" => 1,
    "page_size" => 200,
    "lang" => "en_US",
    "province" => "AB"
  },
  headers: headers,
  receive_timeout: 30_000
)
data3 = Map.get(resp3.body, "data", %{})
list3 = Map.get(data3, "list", [])
IO.puts("Results: #{length(list3)}")
IO.puts("Full response: #{inspect(resp3.body)}")

# Test 3: Calgary without province (let it default)
IO.puts("\n=== Calgary without province ===")
resp4 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: %{
    "community_id_list" => [],
    "house_type" => [],
    "area" => %{
      "lat_min" => 50.84,
      "lat_max" => 51.21,
      "lng_min" => -114.32,
      "lng_max" => -113.86
    },
    "page_num" => 1,
    "page_size" => 200,
    "lang" => "en_US"
  },
  headers: headers,
  receive_timeout: 30_000
)
data4 = Map.get(resp4.body, "data", %{})
list4 = Map.get(data4, "list", [])
IO.puts("Results: #{length(list4)}")
if length(list4) > 0 do
  total = list4 |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total: #{total}")
  IO.puts("First location: #{inspect(hd(list4)["location"])}")
end
