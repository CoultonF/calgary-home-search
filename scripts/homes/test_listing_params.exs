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
secret_key = get_in(resp.body, ["data", "secret", "secret_key"])
IO.puts("Access token: #{access_token != nil}")
IO.puts("Secret key: #{inspect(secret_key)}")
IO.puts("Is encrypted: #{get_in(resp.body, ["data", "secret", "is_encrypted"])}")

headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"}
]

# Now try to encrypt and send
# The JS: Vr({...data, hs_request_timestamp: timestamp}, {key: secretKey})
# Looking at the code: AES-CTR encryption with the secret_key
timestamp = DateTime.utc_now() |> DateTime.to_unix() |> to_string()

search_params = %{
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
  "lang" => "en_US",
  "province" => "AB",
  "hs_request_timestamp" => timestamp
}

# Try AES-128-CTR encryption
key = secret_key  # 16-byte key as string

# Generate random IV (16 bytes)
iv = :crypto.strong_rand_bytes(16)

# Encrypt the JSON payload
plaintext = Jason.encode!(search_params)
ciphertext = :crypto.crypto_one_time(:aes_128_ctr, key, iv, plaintext, true)

# Encode to hex
ctr_hex = Base.encode16(iv, case: :lower)
payload_hex = Base.encode16(ciphertext, case: :lower)

IO.puts("\n=== Encrypted request to mapsearchv3/listing ===")
IO.puts("Key length: #{byte_size(key)}")
IO.puts("IV hex: #{ctr_hex}")
IO.puts("Payload hex length: #{String.length(payload_hex)}")

encrypted_body = %{
  "ctr" => ctr_hex,
  "et_payload" => payload_hex
}

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: encrypted_body,
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.status}")
IO.puts("Body status: #{inspect(Map.get(resp2.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp2.body, "error"))}")
data = Map.get(resp2.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data))}")
if is_list(Map.get(data, "list")) do
  list = Map.get(data, "list", [])
  IO.puts("List count: #{length(list)}")
  if length(list) > 0 do
    first = hd(list)
    IO.puts("First keys: #{inspect(Map.keys(first))}")
    IO.puts("First: #{inspect(Map.take(first, ~w(address list_price lat lng id_listing bedroom bathroom house_area s_r status)))}")
  end
end

# Also try mapsearchv3/list with encryption
IO.puts("\n=== Encrypted request to mapsearchv3/list ===")
resp3 = Req.post!("#{base_url}/search/mapsearchv3/list",
  json: encrypted_body,
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp3.status}")
IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
IO.puts("Error: #{inspect(Map.get(resp3.body, "error"))}")
data3 = Map.get(resp3.body, "data", %{})
IO.puts("Data keys: #{inspect(Map.keys(data3))}")
if is_list(Map.get(data3, "list")) do
  list = Map.get(data3, "list", [])
  IO.puts("List count: #{length(list)}")
  if length(list) > 0 do
    first = hd(list)
    IO.puts("First keys: #{inspect(Map.keys(first))}")
    IO.puts("First: #{inspect(Map.take(first, ~w(address list_price lat lng id_listing bedroom bathroom house_area s_r status)))}")
  end
end
