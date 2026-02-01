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

Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

signin_resp = Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "pass" => password, "login_type" => "normal", "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)

IO.puts("=== Signin response ===")
user_data = get_in(signin_resp.body, ["data", "user"]) || %{}
IO.puts("Province: #{inspect(user_data["province"])}")
IO.puts("User ID: #{inspect(user_data["user_id"])}")
IO.puts("Lang: #{inspect(user_data["lang"])}")
IO.puts("All user keys: #{inspect(Map.keys(user_data))}")

# Now try with HS-User-Id header and signed request
user_id = user_data["user_id"]

full_headers = [
  {"HS-User-Id", to_string(user_id)},
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"},
  {"HS-Client-Latitude", "51.0447"},
  {"HS-Client-Longitude", "-114.0719"}
  | base_headers
]

# Signature function
sign = fn(data, timestamp) ->
  pairs =
    data
    |> Enum.filter(fn {_k, v} -> is_binary(v) or is_number(v) end)
    |> Enum.sort_by(fn {k, _v} -> k end)
    |> Enum.reverse()
    |> Enum.map(fn {k, v} ->
      ek = URI.encode_www_form(k)
      ev = URI.encode_www_form(to_string(v))
      "#{ek}=#{ev}"
    end)
    |> Enum.join("&")
    |> String.downcase()

  :crypto.hash(:md5, pairs <> timestamp <> api_salt) |> Base.encode16(case: :lower)
end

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
signed_body = Map.merge(search_body, %{"signature" => signature, "ts" => timestamp})

IO.puts("\n=== With HS-User-Id header ===")
resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: signed_body,
  headers: full_headers,
  receive_timeout: 30_000
)
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])

if length(list) > 0 do
  first = hd(list)
  IO.puts("First location: #{inspect(first["location"])}")
  total = list |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total: #{total}, Clusters: #{length(list)}")
  calgary = Enum.filter(list, fn i ->
    lat = get_in(i, ["location", "lat"])
    lat && lat > 50.5 && lat < 51.5
  end)
  IO.puts("Calgary clusters: #{length(calgary)}")
else
  IO.puts("No results. Alert: #{inspect(Map.get(data, "alert_message"))}")
end

# Also try with init/app AFTER signin to see if province sticks
IO.puts("\n=== Re-init app after signin ===")
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: full_headers,
  receive_timeout: 15_000
)

timestamp2 = DateTime.utc_now() |> DateTime.to_unix() |> to_string() |> String.slice(0, 10)
signature2 = sign.(search_body, timestamp2)
signed_body2 = Map.merge(search_body, %{"signature" => signature2, "ts" => timestamp2})

resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: signed_body2,
  headers: full_headers,
  receive_timeout: 30_000
)
data3 = Map.get(resp3.body, "data", %{})
list3 = Map.get(data3, "list", [])

if length(list3) > 0 do
  first = hd(list3)
  IO.puts("First location: #{inspect(first["location"])}")
  calgary = Enum.filter(list3, fn i ->
    lat = get_in(i, ["location", "lat"])
    lat && lat > 50.5 && lat < 51.5
  end)
  IO.puts("Calgary clusters: #{length(calgary)} / #{length(list3)}")
end
