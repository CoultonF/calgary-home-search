base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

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

# All headers including location
auth_headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/ab/calgary-real-estate/map"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"},
  {"HS-Client-Latitude", "51.0447"},
  {"HS-Client-Longitude", "-114.0719"},
  {"HS-Client-Location-Timestamp", "#{DateTime.utc_now() |> DateTime.to_unix()}"}
]

# Init with AB
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

# Full Calgary search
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
IO.puts("Results: #{length(list)}")

if length(list) > 0 do
  first = hd(list)
  IO.puts("First location: #{inspect(first["location"])}")
  total = list |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings: #{total}")

  # Check if any are in Calgary coords (lat ~51, lng ~-114)
  calgary_items = Enum.filter(list, fn item ->
    lat = get_in(item, ["location", "lat"])
    lng = get_in(item, ["location", "lon"])
    lat && lng && lat > 50.5 && lat < 51.5 && lng > -115 && lng < -113.5
  end)
  IO.puts("Calgary items: #{length(calgary_items)}")
else
  IO.puts("No results. Alert: #{inspect(Map.get(data, "alert_message"))}")
end

# Also try with id_municipality for Calgary
IO.puts("\n=== With municipality params ===")
search_with_mun = Map.merge(search_body, %{
  "id_municipality" => "Calgary",
  "municipality" => "Calgary"
})
resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_with_mun,
  headers: auth_headers,
  receive_timeout: 30_000
)
data3 = Map.get(resp3.body, "data", %{})
list3 = Map.get(data3, "list", [])
IO.puts("Results: #{length(list3)}")
if length(list3) > 0 do
  first = hd(list3)
  IO.puts("First location: #{inspect(first["location"])}")
  total = list3 |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings: #{total}")
end
