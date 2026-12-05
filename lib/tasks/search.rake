namespace :search do
  desc "Index every post for search again, see Post::Searchable"
  task rebuild: :environment do
    Post.rebuild_search_index
    puts "Indexed #{Post.count} #{"post".pluralize(Post.count)}."
  end
end
