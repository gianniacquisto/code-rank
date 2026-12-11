require "test_helper"

class Admin::TechnologiesControllerTest < ActionDispatch::IntegrationTest
  include AdminTestHelpers
  include ActiveJob::TestHelper

  setup do
    @admin = create_admin
    @rails = technologies(:rails)
  end

  test "a guest is sent to sign in and a member is refused" do
    get admin_technologies_path
    assert_redirected_to new_session_path

    login_as users(:one)
    [ admin_technologies_path, new_admin_technology_path, edit_admin_technology_path(@rails) ].each do |path|
      get path
      assert_response :forbidden
    end
    assert_no_difference "Technology.count" do
      post admin_technologies_path, params: { technology: { name: "Nope" } }
    end
    assert_response :forbidden
    patch admin_technology_path(@rails), params: { technology: { description: "x" } }
    assert_response :forbidden
    assert_nil @rails.reload.description
  end

  test "an admin lists every technology by name, listed or not" do
    Technology.create!(name: "apple")
    login_as @admin
    get admin_technologies_path
    assert_response :success
    names = css_select("#technologies tbody tr td:first-child").map { |cell| cell.text.strip }
    assert_equal names.sort_by(&:downcase), names
    assert_includes names, "apple"
    assert_select "#technologies tr", text: /apple\s+unreviewed, not listed/
    assert_select "#technologies tr", text: /rails\s+rails\/rails\s+reviewed\s+Edit/
    assert_select "a[href=?]", new_admin_technology_path
  end

  test "an admin creates a technology and the repository is synced" do
    login_as @admin
    assert_enqueued_with(job: GithubSyncJob) do
      assert_difference "Technology.count", 1 do
        post admin_technologies_path, params: { technology: { name: "Tandem", description: "  ", homepage_url: "https://example.com", github_repo: "gianniacquisto/tandem", reviewed: "1" } }
      end
    end
    created = Technology.find_by!(name: "Tandem")
    assert_redirected_to edit_admin_technology_path(created)
    assert_nil created.description
    assert created.reviewed?
  end

  test "an admin edits, marks reviewed, and a changed repository is synced again, keeping the slug" do
    login_as @admin
    get edit_admin_technology_path(@rails)
    assert_select "form[action=?]", admin_technology_path(@rails)

    assert_enqueued_with(job: GithubSyncJob) do
      patch admin_technology_path(@rails), params: { technology: { name: "Rails!", description: "A framework.", github_repo: "rails/other" } }
    end
    assert_redirected_to edit_admin_technology_path(@rails)
    @rails.reload
    assert_equal [ "Rails!", "A framework.", "rails" ], [ @rails.name, @rails.description, @rails.slug ]

    unreviewed = Technology.create!(name: "Fresh")
    patch admin_technology_path(unreviewed), params: { technology: { reviewed: "1" } }
    assert unreviewed.reload.reviewed?

    assert_no_enqueued_jobs only: GithubSyncJob do
      patch admin_technology_path(@rails), params: { technology: { description: "Again." } }
    end
  end

  test "invalid input renders the form with 422" do
    login_as @admin
    post admin_technologies_path, params: { technology: { name: "RAILS" } }
    assert_response :unprocessable_entity
    assert_select ".error-messages", /Name has already been taken/

    patch admin_technology_path(@rails), params: { technology: { homepage_url: "http://insecure.example", github_repo: "nope" } }
    assert_response :unprocessable_entity
    assert_select ".error-messages", /https/
    assert_select ".error-messages", /owner\/repository/
  end

  test "the public page links an admin to the edit form, and nobody else" do
    get technology_path(@rails)
    assert_select "a[href=?]", edit_admin_technology_path(@rails), count: 0
    login_as @admin
    get technology_path(@rails)
    assert_select "a[href=?]", edit_admin_technology_path(@rails)
    get admin_root_path
    assert_select "a[href=?]", admin_technologies_path
  end
end
