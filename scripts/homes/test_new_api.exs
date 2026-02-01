alias CalgaryHomeSearch.Scrapers.HouseSigma

config = Application.get_env(:calgary_home_search, HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

common_headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"content-type", "application/json"}
]

# Step 1: Get access token
IO.puts("=== Step 1: Get access token ===")
resp = Req.post!("#{base_url}/init/accesstoken/new",
  json: %{},
  headers: common_headers,
  receive_timeout: 15_000
)
IO.puts("Status: #{resp.status}")
IO.puts("Body: #{inspect(resp.body)}")

access_token =
  case resp.body do
    %{"data" => %{"access_token" => token}} -> token
    %{"data" => data} when is_map(data) -> Map.get(data, "access_token")
    _ -> nil
  end

IO.puts("Access token: #{inspect(access_token && String.slice(access_token, 0..20))}...")

# Step 2: Sign in
IO.puts("\n=== Step 2: Sign in ===")
signin_body = %{
  "email" => email,
  "password" => password,
  "token" => access_token
}

auth_headers = if access_token do
  [{"authorization", "Bearer #{access_token}"} | common_headers]
else
  common_headers
end

resp2 = Req.post!("#{base_url}/auth/user/signin",
  json: signin_body,
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)
IO.puts("Status: #{resp2.status}")
IO.puts("Body keys: #{inspect(Map.keys(resp2.body))}")
IO.puts("Status field: #{inspect(Map.get(resp2.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp2.body, "error"))}")

user_data = Map.get(resp2.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(user_data))}")

# Get cookies from signin
cookies =
  resp2.headers
  |> Enum.filter(fn {name, _} -> String.downcase(name) == "set-cookie" end)
  |> Enum.flat_map(fn {_, values} ->
    values |> List.wrap() |> Enum.map(fn c -> c |> String.split(";") |> hd() |> String.trim() end)
  end)
  |> Enum.reject(&(&1 == ""))
  |> Enum.join("; ")
IO.puts("Cookies: #{inspect(cookies)}")

# Step 3: Try listing search
IO.puts("\n=== Step 3: Search listings ===")

listing_headers = auth_headers
listing_headers = if cookies != "", do: [{"cookie", cookies} | listing_headers], else: listing_headers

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
  "province" => "AB",
  "city_id" => "Calgary",
  "type" => "list",
  "lang" => "en_US"
}

resp3 = Req.post!("#{base_url}/search/mapsearchv3/list",
  json: search_body,
  headers: listing_headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp3.body, "error"))}")

data3 = Map.get(resp3.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data3))}")

if Map.has_key?(data3, "list") do
  list = Map.get(data3, "list", [])
  IO.puts("List count: #{length(list)}")
  if length(list) > 0 do
    first = hd(list)
    IO.puts("First item keys: #{inspect(Map.keys(first))}")
    IO.puts("First address: #{inspect(Map.get(first, "address"))}")
    IO.puts("First price: #{inspect(Map.get(first, "list_price") || Map.get(first, "price"))}")
    IO.puts("First lat/lng: #{inspect({Map.get(first, "lat"), Map.get(first, "lng")})}")
  end
end
