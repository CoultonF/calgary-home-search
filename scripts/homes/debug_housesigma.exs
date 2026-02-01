config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)
IO.puts("Email configured: #{email != nil and email != ""}")
IO.puts("Password configured: #{password != nil and password != ""}")

resp =
  Req.post!("https://housesigma.com/bkv2/api/member/login",
    json: %{"email" => email, "password" => password, "app_id" => "web"},
    headers: [
      {"user-agent",
       "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"},
      {"origin", "https://housesigma.com"},
      {"referer", "https://housesigma.com/"}
    ],
    redirect: false,
    receive_timeout: 15_000
  )

IO.puts("Login status: #{resp.status}")
IO.puts("Login body: #{inspect(resp.body)}")
IO.puts("Headers: #{inspect(resp.headers)}")

# Now try various API paths to find the correct one
token = get_in(resp.body, ["data", "token"])
IO.puts("\nToken from login: #{inspect(token)}")

# Build session headers
auth_headers =
  [
    {"user-agent",
     "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"},
    {"origin", "https://housesigma.com"},
    {"referer", "https://housesigma.com/"}
  ]

auth_headers =
  if token, do: [{"authorization", "Bearer #{token}"} | auth_headers], else: auth_headers

# Try various listing endpoints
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
  "province_id" => "AB",
  "city_id" => "Calgary",
  "type" => "list",
  "app_id" => "web"
}

endpoints = [
  "/bkv2/api/listing/list",
  "/bkv2/api/soldlisting/list",
  "/bkv2/api/listing/search",
  "/bkv2/api/search/listing",
  "/bkv2/api/property/list",
  "/bkv2/api/property/search",
  "/bkv2/api/search/list"
]

for endpoint <- endpoints do
  url = "https://housesigma.com#{endpoint}"
  IO.puts("\n--- Trying: #{endpoint} ---")

  resp =
    Req.post!(url,
      json: search_body,
      headers: auth_headers,
      receive_timeout: 15_000
    )

  IO.puts("Status: #{resp.status}")

  # Show relevant parts of body
  body = resp.body
  error = Map.get(body, "error", %{})
  data = Map.get(body, "data", %{})
  status = Map.get(body, "status")
  IO.puts("Status field: #{inspect(status)}")
  IO.puts("Error: #{inspect(error)}")
  IO.puts("Data keys: #{inspect(Map.keys(data))}")

  if Map.has_key?(data, "list") do
    list = Map.get(data, "list", [])
    IO.puts("List count: #{length(list)}")

    if length(list) > 0 do
      IO.puts("First item: #{inspect(hd(list))}")
    end
  end
end
