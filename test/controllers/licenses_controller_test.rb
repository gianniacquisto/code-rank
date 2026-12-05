require "test_helper"

class LicensesControllerTest < ActionDispatch::IntegrationTest
  test "a guest reads how each kind of material is licensed" do
    get "/license"

    assert_response :success
    assert_select "title", "Licences - Code Rank"
    assert_select "main h1", "Licences"
    assert_equal [ "Posts", "The site's code", "Data from GitHub", "Text written by Code Rank", "Questions" ], css_select("main h2").map(&:text)
    assert_select "main p", /Every post is published under the Creative Commons Attribution 4\.0 International licence \(CC BY 4\.0\)\./
    assert_select "main p", /released under the MIT licence/
    assert_select "main p", /star counts, a repository's own description, its primary language, whether it is archived/
    assert_select "main p", /Code Rank claims no licence over them\./
    assert_select "main p", /Descriptions of topics and technologies written by the site are also CC BY 4\.0\./
  end

  test "every page has a footer linking the licences and the source code" do
    get root_path

    assert_select "body > main + footer.site-footer" do
      assert_select "span", "Posts are CC BY 4.0. Site code is MIT."
      assert_select "a[href=?]", "/license", "Licences"
      assert_select "a[href=?]", "https://github.com/gianniacquisto/code-rank", "Source code"
    end
  end
end
