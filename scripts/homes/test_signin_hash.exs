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
IO.puts("Token: #{access_token != nil}")

auth_headers = [
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"}
  | base_headers
]

# Init app
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

# Get credentials
config = Application.get_env(:calgary_home_search, CalgaryHomeSearch.Scrapers.HouseSigma, [])
email = Keyword.get(config, :email)
password = Keyword.get(config, :password)

IO.puts("\n=== Test 1: Plain password ===")
resp1 = Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "password" => password, "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)
IO.puts("Status: #{resp1.status}")
IO.puts("Body: #{inspect(resp1.body)}")

IO.puts("\n=== Test 2: MD5 hashed password ===")
md5_password = :crypto.hash(:md5, password) |> Base.encode16(case: :lower)
IO.puts("MD5: #{md5_password}")
resp2 = Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "password" => md5_password, "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)
IO.puts("Status: #{resp2.status}")
IO.puts("Body: #{inspect(resp2.body)}")

IO.puts("\n=== Test 3: SHA256 hashed password ===")
sha256_password = :crypto.hash(:sha256, password) |> Base.encode16(case: :lower)
resp3 = Req.post!("#{base_url}/auth/user/signin",
  json: %{"email" => email, "password" => sha256_password, "token" => access_token},
  headers: auth_headers,
  receive_timeout: 15_000,
  redirect: false
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body: #{inspect(resp3.body)}")
