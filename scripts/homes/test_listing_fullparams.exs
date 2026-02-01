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
secret_key = get_in(resp.body, ["data", "secret", "secret_key"])
IO.puts("Token: #{access_token != nil}, Key: #{secret_key}")

auth_headers = [
  {"authorization", "Bearer #{access_token}"},
  {"Hs-Current-URL", "https://housesigma.com/ab/calgary-real-estate/map"}
  | base_headers
]

# Init app with AB province
Req.post!("#{base_url}/init/app",
  json: %{"lang" => "en_US", "province" => "AB"},
  headers: auth_headers,
  receive_timeout: 15_000
)

# Try with full filter params matching what the web UI would send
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

IO.puts("\n=== mapsearchv3/listing with full params ===")
resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_body,
  headers: auth_headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.status}, Body status: #{inspect(Map.get(resp2.body, "status"))}")
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}")
IO.puts("Alert: #{inspect(Map.get(data, "alert_message"))}")

# Now try the encrypted path for mapsearchv3/list
# Implement proper encryption: AES-CTR + RSA-OAEP

# RSA public key from the JS bundle
rsa_pem = "-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDQlOcjEbqprurl2xjoE..."

# Actually, let me get the full key first
IO.puts("\n=== Trying encrypted mapsearchv3/list ===")

# Pad key to 16 chars
padded_key = String.pad_trailing(secret_key, 16, "*") |> String.slice(0, 16)
IO.puts("Padded key: #{padded_key} (#{byte_size(padded_key)} bytes)")

timestamp = DateTime.utc_now() |> DateTime.to_unix() |> to_string() |> String.slice(0, 10)

# Add timestamp to params
params_with_ts = Map.put(search_body, "hs_request_timestamp", timestamp)
plaintext = Jason.encode!(params_with_ts)

# AES-CTR encrypt
iv = :crypto.strong_rand_bytes(16)
ciphertext = :crypto.crypto_one_time(:aes_128_ctr, padded_key, iv, plaintext, true)

# For now, just base64 encode both (skip RSA for IV)
# The server might accept plain base64 IV without RSA
ctr_b64 = Base.encode64(iv)
payload_b64 = Base.encode64(ciphertext)

encrypted_body = %{
  "ctr" => ctr_b64,
  "et_payload" => payload_b64
}

encrypted_headers = [
  {"Hs-Request-Timestamp", timestamp}
  | auth_headers
]

resp3 = Req.post!("#{base_url}/search/mapsearchv3/list",
  json: encrypted_body,
  headers: encrypted_headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp3.body, "error"))}")
data3 = Map.get(resp3.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data3))}")

# Check if response is encrypted
if is_binary(Map.get(data3, "et_payload")) do
  IO.puts("Response is encrypted!")
  resp_payload = Base.decode64!(Map.get(data3, "et_payload"))
  resp_ctr = Base.decode64!(Map.get(data3, "ctr"))
  decrypted = :crypto.crypto_one_time(:aes_128_ctr, padded_key, iv, resp_payload, false)
  IO.puts("Decrypted: #{inspect(decrypted |> String.slice(0, 500))}")
else
  IO.puts("Response is plain: #{inspect(data3)}")
end
