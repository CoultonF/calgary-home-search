base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
api_salt = "ZckdTeV3kGyZd80q"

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

# Init app + signin
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "pass" => password, "login_type" => "normal", "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)

# Signature function
sign = fn(data, timestamp) ->
  # Flatten: only take top-level string/number values
  pairs =
    data
    |> Enum.filter(fn {_k, v} ->
      (is_binary(v) or is_number(v)) and not (is_float(v) and Float.parse(to_string(v)) == :error)
    end)
    |> Enum.sort_by(fn {k, _v} -> k end)
    |> Enum.reverse()
    |> Enum.map(fn {k, v} ->
      ek = URI.encode_www_form(k)
      ev = URI.encode_www_form(to_string(v))
      "#{ek}=#{ev}"
    end)
    |> Enum.join("&")
    |> String.downcase()

  plaintext = pairs <> timestamp <> api_salt
  :crypto.hash(:md5, plaintext) |> Base.encode16(case: :lower)
end

# Build search params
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

timestamp = DateTime.utc_now() |> DateTime.to_unix() |> to_string() |> String.slice(0, 10)
signature = sign.(search_body, timestamp)

signed_body = Map.merge(search_body, %{
  "signature" => signature,
  "ts" => timestamp
})

IO.puts("Timestamp: #{timestamp}")
IO.puts("Signature: #{signature}")
IO.puts("\n=== Signed search ===")

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: signed_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.body["status"]}")
IO.puts("Error: #{inspect(resp2.body["error"])}")

data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Clusters: #{length(list)}")

if length(list) > 0 do
  first = hd(list)
  IO.puts("First location: #{inspect(first["location"])}")
  total = list |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings: #{total}")

  # Check if any are in Calgary
  calgary_items = Enum.filter(list, fn item ->
    lat = get_in(item, ["location", "lat"])
    lng = get_in(item, ["location", "lon"])
    lat && lng && lat > 50.5 && lat < 51.5 && lng > -115 && lng < -113.5
  end)
  IO.puts("Calgary items: #{length(calgary_items)} / #{length(list)}")
  if length(calgary_items) > 0 do
    IO.puts("First Calgary: #{inspect(hd(calgary_items)["location"])}")
  end
end
