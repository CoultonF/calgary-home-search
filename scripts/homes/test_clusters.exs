base_url = "https://housesigma.com/bkv2/api"
user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

# Get access token + secret key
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

headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"}
]

encrypt = fn params ->
  timestamp = DateTime.utc_now() |> DateTime.to_unix() |> to_string()
  payload = Map.put(params, "hs_request_timestamp", timestamp) |> Jason.encode!()
  iv = :crypto.strong_rand_bytes(16)
  ct = :crypto.crypto_one_time(:aes_128_ctr, secret_key, iv, payload, true)
  %{"ctr" => Base.encode16(iv, case: :lower), "et_payload" => Base.encode16(ct, case: :lower)}
end

# Narrow bounding box (downtown Calgary only) to get individual pins
IO.puts("=== Narrow search: Downtown Calgary ===")
search_params = %{
  "community_id_list" => [],
  "house_type" => [],
  "area" => %{
    "lat_min" => 51.04,
    "lat_max" => 51.06,
    "lng_min" => -114.09,
    "lng_max" => -114.05
  },
  "page_num" => 1,
  "page_size" => 50,
  "lang" => "en_US",
  "province" => "AB"
}

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: encrypt.(search_params),
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.status}")
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}")

if length(list) > 0 do
  # Show all items
  for item <- Enum.take(list, 5) do
    IO.puts("\n--- Item ---")
    IO.puts("Type: #{inspect(item["type"])}")
    IO.puts("Count: #{inspect(item["count"])}")
    IO.puts("Label: #{inspect(item["label"])}")
    IO.puts("Location: #{inspect(item["location"])}")
    IO.puts("IDs: #{inspect(item["ids"])}")
    IO.puts("All keys: #{inspect(Map.keys(item))}")

    # If it's an individual listing (count=1 or has listing data)
    if item["count"] == 1 || Map.has_key?(item, "id_listing") do
      IO.puts("*** Individual listing found ***")
      IO.inspect(item, label: "Full data")
    end
  end

  # Try to get IDs from clusters
  all_ids =
    list
    |> Enum.flat_map(fn item ->
      cond do
        is_list(item["ids"]) -> item["ids"]
        is_binary(item["ids"]) && item["ids"] != "" -> [item["ids"]]
        true -> []
      end
    end)

  IO.puts("\n=== Collected IDs: #{length(all_ids)} ===")
  IO.puts("First 5: #{inspect(Enum.take(all_ids, 5))}")

  if length(all_ids) > 0 do
    # Try /listing/preview/many with IDs
    IO.puts("\n=== Try /listing/preview/many ===")
    preview_ids = Enum.take(all_ids, 3) |> Enum.join(",")
    resp3 = Req.post!("#{base_url}/listing/preview/many",
      json: encrypt.(%{"id_listing" => preview_ids}),
      headers: headers,
      receive_timeout: 30_000
    )
    IO.puts("Status: #{resp3.status}")
    IO.puts("Body status: #{inspect(Map.get(resp3.body, "status"))}")
    IO.puts("Error: #{inspect(Map.get(resp3.body, "error"))}")
    data3 = Map.get(resp3.body, "data", %{})
    IO.puts("Data keys: #{inspect(Map.keys(data3))}")
    if is_list(Map.get(data3, "list")) do
      plist = Map.get(data3, "list", [])
      IO.puts("Preview count: #{length(plist)}")
      if length(plist) > 0 do
        first = hd(plist)
        IO.puts("First preview keys: #{inspect(Map.keys(first))}")
        IO.puts("First preview: #{inspect(first)}")
      end
    else
      IO.puts("Data: #{inspect(data3)}")
    end
  end
end
