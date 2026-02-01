import maplibregl from "maplibre-gl"

const MapHook = {
  mounted() {
    this.boundaryFillLayers = []
    this.boundaryGeojson = null
    this.defaultCenter = [-114.0719, 51.0447]
    this.defaultZoom = 11

    this.map = new maplibregl.Map({
      container: this.el,
      style: {
        version: 8,
        sources: {
          osm: {
            type: "raster",
            tiles: ["https://tile.openstreetmap.org/{z}/{x}/{y}.png"],
            tileSize: 256,
            attribution: "&copy; OpenStreetMap contributors",
          },
        },
        layers: [
          {
            id: "osm",
            type: "raster",
            source: "osm",
          },
        ],
      },
      center: [-114.0719, 51.0447], // Calgary
      zoom: 11,
    })

    this.map.addControl(new maplibregl.NavigationControl())

    this.map.on("load", () => {
      this.pushEvent("map_ready", {})
    })

    this.map.on("click", (e) => {
      this.pushEvent("map_click", {
        lat: e.lngLat.lat,
        lng: e.lngLat.lng,
      })
    })

    this.handleEvent("update_layers", ({ layers }) => {
      layers.forEach((layer) => {
        const sourceId = `layer-${layer.id}`

        if (this.map.getSource(sourceId)) {
          this.map.getSource(sourceId).setData(layer.geojson)
        } else {
          this.map.addSource(sourceId, {
            type: "geojson",
            data: layer.geojson,
          })

          if (layer.layer_type === "polygon") {
            const fillId = `${sourceId}-fill`
            this.map.addLayer({
              id: fillId,
              type: "fill",
              source: sourceId,
              paint: {
                "fill-color": layer.color || "#088",
                "fill-opacity": 0.15,
              },
            })
            this.map.addLayer({
              id: `${sourceId}-stroke`,
              type: "line",
              source: sourceId,
              paint: {
                "line-color": layer.color || "#088",
                "line-width": 1.5,
              },
            })

            // Store GeoJSON and add click handler for Community Boundaries polygons
            if (layer.name === "Community Boundaries") {
              this.boundaryGeojson = layer.geojson
              this.boundaryFillLayers.push(fillId)
              this.map.on("click", fillId, (e) => {
                if (e.features && e.features.length > 0) {
                  const feature = e.features[0]
                  const props = feature.properties
                  this.pushEvent("boundary_clicked", { name: props.name || "" })
                  e.originalEvent.stopPropagation()

                  // Zoom to the clicked boundary
                  const bounds = new maplibregl.LngLatBounds()
                  const coords = feature.geometry.coordinates
                  const flatten = (arr) => {
                    if (typeof arr[0] === "number") {
                      bounds.extend(arr)
                    } else {
                      arr.forEach(flatten)
                    }
                  }
                  flatten(coords)
                  if (!bounds.isEmpty()) {
                    this.map.fitBounds(bounds, { padding: 60, duration: 800 })
                  }
                }
              })
              this.map.on("mouseenter", fillId, () => {
                this.map.getCanvas().style.cursor = "pointer"
              })
              this.map.on("mouseleave", fillId, () => {
                this.map.getCanvas().style.cursor = ""
              })
            }
          } else if (layer.layer_type === "line") {
            this.map.addLayer({
              id: `${sourceId}-line`,
              type: "line",
              source: sourceId,
              paint: {
                "line-color": layer.color || "#4a9",
                "line-width": 2,
              },
            })
          }
        }
      })
    })

    this.handleEvent("update_listings", ({ listings }) => {
      const geojson = {
        type: "FeatureCollection",
        features: listings
          .filter((l) => l.lat && l.lng)
          .map((l) => ({
            type: "Feature",
            geometry: {
              type: "Point",
              coordinates: [l.lng, l.lat],
            },
            properties: {
              id: l.id,
              address: l.address,
              price: l.price,
              status: l.status,
            },
          })),
      }

      if (this.map.getSource("listings")) {
        this.map.getSource("listings").setData(geojson)
      } else {
        this.map.addSource("listings", {
          type: "geojson",
          data: geojson,
          cluster: true,
          clusterMaxZoom: 14,
          clusterRadius: 50,
        })

        this.map.addLayer({
          id: "listing-clusters",
          type: "circle",
          source: "listings",
          filter: ["has", "point_count"],
          paint: {
            "circle-color": [
              "step",
              ["get", "point_count"],
              "#51bbd6",
              10,
              "#f1f075",
              30,
              "#f28cb1",
            ],
            "circle-radius": [
              "step",
              ["get", "point_count"],
              20,
              10,
              30,
              30,
              40,
            ],
          },
        })

        this.map.addLayer({
          id: "cluster-count",
          type: "symbol",
          source: "listings",
          filter: ["has", "point_count"],
          layout: {
            "text-field": "{point_count_abbreviated}",
            "text-size": 12,
          },
        })

        this.map.addLayer({
          id: "listing-points",
          type: "circle",
          source: "listings",
          filter: ["!", ["has", "point_count"]],
          paint: {
            "circle-color": "#e55e5e",
            "circle-radius": 8,
            "circle-stroke-width": 2,
            "circle-stroke-color": "#fff",
          },
        })

        this.map.on("click", "listing-points", (e) => {
          const props = e.features[0].properties
          this.pushEvent("listing_clicked", { id: props.id })
        })

        this.map.on("mouseenter", "listing-points", () => {
          this.map.getCanvas().style.cursor = "pointer"
        })

        this.map.on("mouseleave", "listing-points", () => {
          this.map.getCanvas().style.cursor = ""
        })
      }
    })

    this.handleEvent("highlight_boundary", ({ name }) => {
      this.boundaryFillLayers.forEach((fillId) => {
        const strokeId = fillId.replace("-fill", "-stroke")

        if (name) {
          const match = ["==", ["downcase", ["get", "name"]], name.toLowerCase()]
          this.map.setPaintProperty(fillId, "fill-color", [
            "case",
            match,
            "#ff6600",
            "#0088aa",
          ])
          this.map.setPaintProperty(fillId, "fill-opacity", [
            "case",
            match,
            0.35,
            0.15,
          ])
          this.map.setPaintProperty(strokeId, "line-color", [
            "case",
            match,
            "#ff6600",
            "#0088aa",
          ])
          this.map.setPaintProperty(strokeId, "line-width", [
            "case",
            match,
            3,
            1.5,
          ])
        } else {
          this.map.setPaintProperty(fillId, "fill-color", "#0088aa")
          this.map.setPaintProperty(fillId, "fill-opacity", 0.15)
          this.map.setPaintProperty(strokeId, "line-color", "#0088aa")
          this.map.setPaintProperty(strokeId, "line-width", 1.5)
          this.map.flyTo({
            center: this.defaultCenter,
            zoom: this.defaultZoom,
            duration: 800,
          })
        }
      })
    })

    this.handleEvent("fly_to_boundary", ({ name }) => {
      if (!name || !this.boundaryGeojson) return

      const features = this.boundaryGeojson.features || []
      const feature = features.find(
        (f) =>
          f.properties &&
          f.properties.name &&
          f.properties.name.toLowerCase() === name.toLowerCase()
      )

      if (feature) {
        const bounds = new maplibregl.LngLatBounds()
        const flatten = (arr) => {
          if (typeof arr[0] === "number") {
            bounds.extend(arr)
          } else {
            arr.forEach(flatten)
          }
        }
        flatten(feature.geometry.coordinates)
        if (!bounds.isEmpty()) {
          this.map.fitBounds(bounds, { padding: 60, duration: 800 })
        }
      }
    })

    this.handleEvent("toggle_layer", ({ layer_id, visible }) => {
      const sourceId = `layer-${layer_id}`
      const layerIds = this.map
        .getStyle()
        .layers.filter((l) => l.source === sourceId)
        .map((l) => l.id)

      layerIds.forEach((id) => {
        this.map.setLayoutProperty(
          id,
          "visibility",
          visible ? "visible" : "none"
        )
      })
    })
  },

  destroyed() {
    if (this.map) {
      this.map.remove()
    }
  },
}

export default MapHook
