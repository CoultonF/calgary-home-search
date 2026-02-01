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

headers = [
  {"user-agent", user_agent},
  {"origin", "https://housesigma.com"},
  {"referer", "https://housesigma.com/"},
  {"HS-Client-Type", "desktop_v7"},
  {"HS-Client-Version", "7.21.152"},
  {"authorization", "Bearer #{access_token}"}
]

# mapsearchv3/listing WITHOUT encryption (just plain JSON)
IO.puts("\n=== mapsearchv3/listing - Plain JSON, Downtown Calgary ===")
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
  "page_size" => 200,
  "lang" => "en_US",
  "province" => "AB"
}

resp2 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_params,
  headers: headers,
  receive_timeout: 30_000
)
IO.puts("Status: #{resp2.status}")
data = Map.get(resp2.body, "data", %{})
list = Map.get(data, "list", [])
IO.puts("Results: #{length(list)}")

if length(list) > 0 do
  first = hd(list)
  IO.puts("First type: #{inspect(first["type"])}")
  IO.puts("First location: #{inspect(first["location"])}")
  IO.puts("First count: #{inspect(first["count"])}")

  # Check if any individual listings (not clusters)
  singles = Enum.filter(list, fn item -> item["type"] != "cluster" end)
  IO.puts("Non-cluster items: #{length(singles)}")

  if length(singles) > 0 do
    IO.puts("First single: #{inspect(hd(singles))}")
  end

  # Show all types
  types = Enum.map(list, & &1["type"]) |> Enum.uniq()
  IO.puts("Types found: #{inspect(types)}")

  # Show locations to verify they're in Calgary
  for item <- Enum.take(list, 3) do
    IO.puts("  Location: #{inspect(item["location"])}, Count: #{item["count"]}")
  end
end

# Try with wider Calgary box
IO.puts("\n=== Wider Calgary box ===")
search_wide = %{
  "community_id_list" => [],
  "house_type" => [],
  "area" => %{
    "lat_min" => 50.84,
    "lat_max" => 51.21,
    "lng_min" => -114.32,
    "lng_max" => -113.86
  },
  "page_num" => 1,
  "page_size" => 200,
  "lang" => "en_US",
  "province" => "AB"
}

resp3 = Req.post!("#{base_url}/search/mapsearchv3/listing",
  json: search_wide,
  headers: headers,
  receive_timeout: 30_000
)
data3 = Map.get(resp3.body, "data", %{})
list3 = Map.get(data3, "list", [])
IO.puts("Results: #{length(list3)}")

if length(list3) > 0 do
  total_count = list3 |> Enum.map(& &1["count"]) |> Enum.sum()
  IO.puts("Total listings in clusters: #{total_count}")

  for item <- Enum.take(list3, 3) do
    IO.puts("  Location: #{inspect(item["location"])}, Count: #{item["count"]}, IDs sample: #{inspect(Enum.take(item["ids"] || [], 2))}")
  end

  # Get all IDs
  all_ids = Enum.flat_map(list3, fn item -> item["ids"] || [] end)
  IO.puts("Total IDs: #{length(all_ids)}")

  # Try /listing/preview/many WITHOUT encryption
  if length(all_ids) > 0 do
    IO.puts("\n=== /listing/preview/many (no encryption) ===")
    preview_ids = Enum.take(all_ids, 5) |> Enum.join(",")
    resp4 = Req.post!("#{base_url}/listing/preview/many",
      json: %{"id_listing" => preview_ids},
      headers: headers,
      receive_timeout: 30_000
    )
    IO.puts("Status: #{resp4.status}")
    IO.puts("Body status: #{inspect(Map.get(resp4.body, "status"))}")
    IO.puts("Error: #{inspect(Map.get(resp4.body, "error"))}")
    data4 = Map.get(resp4.body, "data", %{})

    if is_map(data4) and map_size(data4) > 1 do
      IO.puts("Data keys: #{inspect(Map.keys(data4))}")
      if is_list(data4["list"]) do
        IO.puts("Preview count: #{length(data4["list"])}")
        if length(data4["list"]) > 0 do
          first = hd(data4["list"])
          IO.puts("First preview keys: #{inspect(Map.keys(first))}")
          IO.inspect(first, label: "Full first listing", pretty: true, limit: :infinity)
        end
      end
    else
      IO.puts("Data: #{inspect(data4)}")
    end
  end
end
