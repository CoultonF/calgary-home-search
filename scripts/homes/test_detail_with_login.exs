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
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"},
  {"HS-Client-Latitude", "51.0447"},
  {"HS-Client-Longitude", "-114.0719"}
  | base_headers
]

# Init app
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

# Signin
config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

signin_resp = Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "pass" => password, "login_type" => "normal", "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)
IO.puts("Signin: #{inspect(signin_resp.body["status"])}")

# Get listing IDs
search_body = %{
  "community_id_list" => [],
  "house_type" => ["all"],
  "area" => %{
    "lat_min" => 50.84, "lat_max" => 51.21,
    "lng_min" => -114.32, "lng_max" => -113.86
  },
  "list_type" => [1],
  "listing_days" => 0,
  "sold_days" => 90,
  "page_num" => 1,
  "page_size" => 500,
  "lang" => "en_US",
  "province" => "AB"
}

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
data = Map.get(resp2.body, "data", %{})
clusters = Map.get(data, "list", [])
all_ids = Enum.flat_map(clusters, fn c -> Map.get(c, "ids", []) end)
IO.puts("Got #{length(all_ids)} IDs from #{length(clusters)} clusters")

# Try detail_v2 on first 3 IDs
for id <- Enum.take(all_ids, 3) do
  IO.puts("\n=== Detail for #{id} ===")
  detail_resp = Req.post!("#{base_url}/listing/info/detail_v2",
    json: %{"id_listing" => id, "lang" => "en_US", "province" => "AB"},
    headers: auth_headers,
    receive_timeout: 15_000
  )
  IO.puts("Status: #{detail_resp.body["status"]}")
  if detail_resp.body["status"] do
    house = get_in(detail_resp.body, ["data", "house"]) || %{}
    IO.puts("Address: #{house["address"]}")
    IO.puts("Price: #{house["price_int"]}")
    IO.puts("Lat/Lng: #{house["lat"]}/#{house["lng"]}")
    IO.puts("Bedrooms: #{house["bedroom"]}")
  else
    IO.puts("Error: #{inspect(detail_resp.body["error"])}")
    # Show data keys to understand the response
    data_keys = Map.keys(Map.get(detail_resp.body, "data", %{}))
    IO.puts("Data keys: #{inspect(data_keys)}")
  end
end
