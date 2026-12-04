namespace :users do
  desc "Make a user an admin: bin/rails \"users:promote[github_username]\""
  task :promote, [ :github_username ] => :environment do |_task, args|
    username = args[:github_username].presence or raise "Usage: bin/rails \"users:promote[github_username]\""
    users = User.where(username: username).to_a

    raise "No user has the username #{username}." if users.empty?
    # A renamed login can be taken by someone else, so the name alone may not say who is meant.
    raise "#{users.size} users have the username #{username} (ids #{users.map(&:id).join(", ")}). Nobody was promoted." if users.many?

    users.first.admin!
    puts "#{username} is now an admin (user id #{users.first.id})."
  end
end
