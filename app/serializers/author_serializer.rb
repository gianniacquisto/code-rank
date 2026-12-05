# The public profile of a post's author, and nothing else about the user, see docs/export.md.
class AuthorSerializer
  def self.call(user)
    {
      id: user.id,
      name: user.display_name,
      # username is the login GitHub gave at the last sign-in.
      accounts: user.identities.select { |identity| identity.provider == "github" }.sort_by(&:id).map do |identity|
        { provider: identity.provider, id: identity.uid, login: user.username, url: ("https://github.com/#{user.username}" if user.username.present?) }
      end
    }
  end
end
