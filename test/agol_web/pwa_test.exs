defmodule AgolWeb.PwaTest do
  use AgolWeb.ConnCase, async: true

  test "the manifest describes an installable app with existing icons", %{conn: conn} do
    manifest = conn |> get("/manifest.json") |> json_response(200)

    assert manifest["name"] =~ "Another Game of Life"
    assert manifest["short_name"] == "agol"
    assert manifest["start_url"] == "/"
    assert manifest["display"] == "fullscreen"

    sizes = for icon <- manifest["icons"], do: {icon["sizes"], icon["purpose"]}
    assert {"192x192", "any"} in sizes
    assert {"512x512", "any"} in sizes
    assert {"512x512", "maskable"} in sizes

    for icon <- manifest["icons"] do
      conn = get(build_conn(), icon["src"])
      assert conn.status == 200, "#{icon["src"]} is missing"
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ icon["type"]
    end
  end

  test "the page links the manifest, icons and theme colours", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)

    assert html =~ ~s(rel="manifest" href="/manifest.json")
    assert html =~ ~s(rel="icon" href="/icons/icon.svg")
    assert html =~ ~s(rel="apple-touch-icon")
    assert html =~ ~s(name="theme-color")
  end

  # In production ~p"/file" becomes /file-<hash>.ext, which Plug.Static's `only`
  # list doesn't serve for top-level files (only whole folders like icons/).
  # Dev and test don't digest, so the page test above can't catch it.
  test "the layout doesn't digest top-level static files" do
    layout = File.read!("lib/agol_web/components/layouts/root.html.heex")

    for file <- AgolWeb.static_paths(), String.contains?(file, ".") do
      refute layout =~ ~s(~p"/#{file}"), "link /#{file} without ~p"
    end
  end

  test "the offline page is served", %{conn: conn} do
    assert conn |> get("/offline.html") |> response(200) =~ "No connection"
  end

  test "the service worker is served from the root" do
    # sw.js is built from assets/js/sw.ts (mix assets.build).
    assert "sw.js" in AgolWeb.static_paths()
  end
end
