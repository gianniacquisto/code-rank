class User < ApplicationRecord
  # Kept in the database until production has backups (COD-59).
  self.ignored_columns = %w[password_digest adminFlag]

  has_many :identities, dependent: :destroy
  has_many :sessions, dependent: :destroy
  has_many :stars, dependent: :destroy
  has_many :technologies, through: :stars

  enum :role, { member: "member", admin: "admin" }

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # The user an OmniAuth sign-in belongs to: the one holding that identity, else
  # the one with the same verified email, else a new one. The stored role and a
  # returning user's email are never taken from the provider.
  def self.from_omniauth(auth)
    transaction do
      user = Identity.find_by(provider: auth.provider, uid: auth.uid)&.user || first_sign_in(auth)
      user.update!(username: auth.info.nickname, name: auth.info.name, avatar_url: auth.info.image)
      user
    end
  end

  def self.first_sign_in(auth)
    email = verified_email(auth)

    if email && (user = find_by(email_address: email))
      # Nobody proved the row's email before now, so whoever was signed in to it is signed out.
      user.sessions.destroy_all
    else
      user = create!(email_address: email)
    end

    user.identities.create!(provider: auth.provider, uid: auth.uid)
    user
  end

  # The primary verified email, else any verified one. Unverified emails are never used.
  def self.verified_email(auth)
    verified = Array(auth.extra&.all_emails).select { |email| email["verified"] == true }
    (verified.find { |email| email["primary"] } || verified.first)&.fetch("email").presence
  end
  private_class_method :first_sign_in, :verified_email
end
