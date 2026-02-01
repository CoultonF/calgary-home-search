base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

base_headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"}
]

resp = Req.post!("#{base_url}/init/accesstoken/new",
  json: %{},
  headers: base_headers,
  receive_timeout: 15_000
)
access_token = get_in(resp.body, ["data", "access_token"])
secret_key = get_in(resp.body, ["data", "secret", "secret_key"])
IO.puts("Secret key: #{inspect(secret_key)}")

auth_headers = [
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"},
  {"HS-Client-Latitude", "51.0447"},
  {"HS-Client-Longitude", "-114.0719"}
  | base_headers
]

config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "pass" => password, "login_type" => "normal", "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)

# Narrow bounding box to get individual listings (not clusters)
narrow_body = %{
  "community_id_list" => [],
  "house_type" => ["all"],
  "area" => %{
    "lat_min" => 51.04, "lat_max" => 51.055,
    "lng_min" => -114.08, "lng_max" => -114.06
  },
  "list_type" => [1],
  "listing_days" => 0,
  "sold_days" => 90,
  "page_num" => 1,
  "page_size" => 200,
  "lang" => "en_US",
  "province" => "AB"
}

IO.puts("\n=== Narrow search (downtown) ===")
resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: narrow_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}")

for {item, idx} <- Enum.with_index(Enum.take(list, 3)) do
  IO.puts("\n--- Item #{idx} ---")
  IO.inspect(item, pretty: true, limit: :infinity)
end

# Also try listing/info/preview/many
IO.puts("\n=== Trying listing/info/preview/many ===")
ids = Enum.flat_map(list, fn c -> Map.get(c, "ids", []) end) |> Enum.take(5)
IO.puts("IDs: #{inspect(ids)}")

resp3 = Req.post!("#{base_url}/listing/info/preview/many",
  json: %{"id_listing_list" => ids, "lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)
IO.puts("Status: #{resp3.body["status"]}")
IO.puts("Error: #{inspect(resp3.body["error"])}")
if resp3.body["status"] do
  preview_data = Map.get(resp3.body, "data", %{})
  IO.puts("Data keys: #{inspect(Map.keys(preview_data))}")
  IO.inspect(preview_data, pretty: true, limit: 500)
end
