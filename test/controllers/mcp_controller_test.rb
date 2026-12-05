require "test_helper"

# The contract of POST /mcp, see docs/mcp.md.
class McpControllerTest < ActionDispatch::IntegrationTest
  include RateLimitTestHelpers

  test "initialize answers plain JSON with the version asked for and the tools capability" do
    rpc "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "t", version: "1" } }

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal "2.0", response.parsed_body["jsonrpc"]
    assert_equal 1, response.parsed_body["id"]
    assert_equal "2025-06-18", result["protocolVersion"]
    assert_equal({ "tools" => {} }, result["capabilities"])
    assert_equal "code-rank", result.dig("serverInfo", "name")
    assert result.dig("serverInfo", "version").present?
    assert_match "cite", result["instructions"]
    assert_nil response.headers["Mcp-Session-Id"]
    assert_nil response.headers["Set-Cookie"]
  end

  test "initialize offers the newest version when it does not know the one asked for" do
    rpc "initialize", { protocolVersion: "1999-01-01" }

    assert_equal "2025-11-25", result["protocolVersion"]
  end

  test "ping answers an empty result" do
    rpc "ping", id: "a-string-id"

    assert_equal({ "jsonrpc" => "2.0", "id" => "a-string-id", "result" => {} }, response.parsed_body)
  end

  test "a notification, or a response of the client's, is accepted without a body" do
    [
      { jsonrpc: "2.0", method: "notifications/initialized" },
      { jsonrpc: "2.0", method: "notifications/cancelled", params: { requestId: 1 } },
      { jsonrpc: "2.0", id: 7, result: {} }
    ].each do |message|
      post_mcp message.to_json

      assert_response :accepted, message.inspect
      assert_empty response.body
    end
  end

  test "an unknown method is -32601" do
    rpc "resources/list"

    assert_response :success
    assert_rpc_error(-32601, id: 1)
  end

  test "a body that is not JSON is a parse error" do
    [ "{nope", "", "\xFF".b, "[" * 200 ].each do |body|
      post_mcp body

      assert_response :bad_request, body.inspect
      assert_rpc_error(-32700, id: nil)
    end
  end

  test "a batch, or anything else that is no JSON-RPC 2.0 message, is refused" do
    [
      [ { jsonrpc: "2.0", id: 1, method: "ping" } ],
      "ping",
      { id: 1, method: "ping" },
      { jsonrpc: "2.0", id: 1 },
      { jsonrpc: "2.0", id: nil, method: "ping" },
      { jsonrpc: "2.0", id: { a: 1 }, method: "ping" },
      { jsonrpc: "2.0", id: 1, method: 5 }
    ].each do |message|
      post_mcp message.to_json

      assert_response :bad_request, message.inspect
      assert_rpc_error(-32600, id: nil)
    end
  end

  test "an MCP-Protocol-Version header the server does not speak is refused" do
    rpc "ping", headers: { "MCP-Protocol-Version" => "1999-01-01" }

    assert_response :bad_request
    assert_rpc_error(-32600, id: nil)

    rpc "ping", headers: { "MCP-Protocol-Version" => "2025-11-25" }

    assert_response :success
  end

  test "GET and DELETE answer 405" do
    %i[ get delete ].each do |verb|
      send verb, "/mcp"

      assert_response :method_not_allowed, verb
      assert_equal "POST", response.headers["Allow"]
    end
  end

  test "an Origin header and a form content type change nothing" do
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "ping" }.to_json,
      headers: { "Content-Type" => "application/x-www-form-urlencoded", "Origin" => "https://elsewhere.example" }

    assert_equal({}, result)
  end

  test "tools/list names the four tools with their inputs" do
    rpc "tools/list"

    tools = result["tools"].index_by { |tool| tool["name"] }
    assert_equal %w[ search_posts get_post list_topics get_technology ], tools.keys
    assert_equal({ "search_posts" => %w[query topic technology limit], "get_post" => %w[slug], "list_topics" => [], "get_technology" => %w[name] },
      tools.transform_values { |tool| tool.dig("inputSchema", "properties").keys })
    assert_equal %w[query], tools["search_posts"].dig("inputSchema", "required")
    assert_equal [ 1, 25, 10 ], tools["search_posts"].dig("inputSchema", "properties", "limit").values_at("minimum", "maximum", "default")
    tools.each_value do |tool|
      assert tool["description"].present?
      assert_equal "object", tool.dig("inputSchema", "type")
      assert_equal false, tool.dig("inputSchema", "additionalProperties")
      assert_equal true, tool.dig("annotations", "readOnlyHint")
      assert_not tool.key?("outputSchema")
    end
  end

  test "an unknown tool or a malformed call is -32602" do
    [
      nil,
      "search_posts",
      {},
      { name: "delete_post", arguments: {} },
      { name: "list_topics", arguments: [] },
      { name: "list_topics", arguments: { extra: 1 } }
    ].each do |params|
      rpc "tools/call", params

      assert_response :success, params.inspect
      assert_rpc_error(-32602, id: 1)
    end
  end

  test "each caller gets 60 requests a minute, then 429 with Retry-After and a JSON-RPC error" do
    counting_rate_limits(McpController) do
      60.times { rpc "ping" }
      assert_response :success

      rpc "ping", id: "over"

      assert_response :too_many_requests
      assert_equal "60", response.headers["Retry-After"]
      assert_rpc_error(-32000, id: "over")
      assert_match "Too many requests", response.parsed_body.dig("error", "message")

      post_mcp "{nope"
      assert_response :too_many_requests
      assert_rpc_error(-32000, id: nil)

      travel 61.seconds
      rpc "ping"
      assert_response :success
    end
  end

  # In production a request reaches Rails through kamal-proxy, which writes the caller into X-Forwarded-For
  # in place of anything the caller wrote there, and Thruster, which adds kamal-proxy's private address.
  test "behind the proxies the limit counts the caller, not the proxy" do
    counting_rate_limits(McpController) do
      from = ->(caller) { { env: { "REMOTE_ADDR" => "127.0.0.1" }, headers: { "X-Forwarded-For" => "#{caller}, 172.18.0.2" } } }
      60.times { rpc "ping", **from.("203.0.113.7") }
      rpc "ping", **from.("203.0.113.7")
      assert_response :too_many_requests

      rpc "ping", **from.("198.51.100.9")
      assert_response :success
    end
  end

  private
    def post_mcp(body, headers: {}, env: {})
      post "/mcp", params: body, env: env,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }.merge(headers)
    end

    def rpc(method, params = nil, id: 1, **options)
      post_mcp({ jsonrpc: "2.0", id: id, method: method, params: params }.compact.to_json, **options)
    end

    def result
      response.parsed_body.fetch("result")
    end

    def assert_rpc_error(code, id:)
      body = response.parsed_body
      assert_equal %w[ jsonrpc id error ], body.keys
      id.nil? ? assert_nil(body["id"]) : assert_equal(id, body["id"])
      assert_equal code, body.dig("error", "code")
      assert body.dig("error", "message").present?
    end
end
