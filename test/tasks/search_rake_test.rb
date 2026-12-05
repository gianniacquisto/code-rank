require "test_helper"
require "rake"

class SearchRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("search:rebuild")
    Rake::Task["search:rebuild"].reenable
  end

  test "rebuild indexes every post again and says how many" do
    users(:one).posts.create!(title: "Heron", body: "b")
    Post.connection.execute("DELETE FROM post_search")

    assert_output("Indexed 1 post.\n") { Rake::Task["search:rebuild"].invoke }

    assert_equal 1, Post.search("heron").count
  end
end
