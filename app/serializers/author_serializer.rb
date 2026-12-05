# The public profile of a post's author, and nothing else about the user, see docs/export.md.
class AuthorSerializer
  def self.call(user)
    {
      id: user.id,
      name: user.display_name,
      accounts: Array(user.latest_identity("github")).map { |identity| account(user, identity) }
    }
  end

  # username is the login GitHub gave at the last sign-in, so it belongs to that
  # identity only. Listing another one would mislabel it and link the two accounts.
  def self.account(user, identity)
    { provider: identity.provider, id: identity.uid, login: user.username, url: ("https://github.com/#{user.username}" if user.username.present?) }
  end
  private_class_method :account
end
