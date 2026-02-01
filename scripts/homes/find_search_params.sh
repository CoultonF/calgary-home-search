#!/bin/bash
echo "=== mapsearchv3 function and params ==="
grep -oP '.{0,200}mapsearchv3/(list|listing).{0,300}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== status/filter params sent to search ==="
grep -oP '.{0,200}listing_status.{0,200}' /tmp/hs_bundle.js | head -5
grep -oP '.{0,200}for_sale.{0,200}' /tmp/hs_bundle.js | grep -i 'status\|search\|param\|body' | head -5

echo ""
echo "=== search params builder ==="
grep -oP '.{0,200}searchParams\b.{0,200}' /tmp/hs_bundle.js | head -5
grep -oP '.{0,200}mapSearchParams\b.{0,200}' /tmp/hs_bundle.js | head -5
grep -oP '.{0,200}getSearchParams\b.{0,200}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== listing_days / sold_days ==="
grep -oP '.{0,100}listing_days.{0,100}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== id_municipality ==="
grep -oP '.{0,100}id_municipality.{0,100}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== s_r field (sale/rent) ==="
grep -oP '.{0,100}s_r.{0,100}' /tmp/hs_bundle.js | grep -iv 'user\|class\|style\|css\|html' | head -10
