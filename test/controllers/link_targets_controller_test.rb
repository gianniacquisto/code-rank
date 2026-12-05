require "test_helper"

class LinkTargetsControllerTest < ActionDispatch::IntegrationTest
  test "a guest gets nothing, and signing in later does not lead back to the JSON" do
    get link_targets_path(q: "r")

    assert_response :unauthorized
    assert_empty response.body

    login_as_member
    assert_redirected_to root_url
  end

  test "answers technologies and topics whose name starts with the query, in name order" do
    login_as_member
    Technology.create!(name: "Webpack", reviewed: true)

    get link_targets_path(q: "WEB")

    assert_equal [ { "type" => "topic", "name" => "Web dev" }, { "type" => "technology", "name" => "Webpack" } ], response.parsed_body
    get link_targets_path(q: "eb")
    assert_equal [], response.parsed_body
  end

  test "answers ten at most, takes wildcards as text and leaves out names a link cannot hold" do
    login_as_member
    12.times { |number| Technology.create!(name: "lib #{number.to_s.rjust(2, "0")}", reviewed: true) }
    Technology.create!(name: "a[1]", reviewed: true)

    get link_targets_path(q: "lib")
    assert_equal (0..9).map { |number| "lib 0#{number}" }, response.parsed_body.pluck("name")

    [ "%", "_", "a[", "x" * 60_000 ].each do |query|
      get link_targets_path, params: { q: query }
      assert_equal [], response.parsed_body, query.first(5)
    end
  end

  private
    def login_as_member
      login_as users(:one)
    end
end
