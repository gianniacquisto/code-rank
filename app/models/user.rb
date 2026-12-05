class User < ApplicationRecord
  include Moderatable

  # Kept in the database until production has backups (COD-59).
  self.ignored_columns = %w[password_digest adminFlag]

  # A published slug is never reused, so an author with posts cannot be deleted.
  has_many :posts, foreign_key: :author_id, inverse_of: :author, dependent: :restrict_with_error
  has_many :identities, dependent: :destroy
  has_many :sessions, dependent: :destroy
  # Nothing deletes uploads yet, and a file keeps its owner.
  has_many :uploads, dependent: :restrict_with_error
  # An admin who has acted cannot be deleted: the log names them.
  has_many :moderation_actions, class_name: "ModerationEvent", foreign_key: :actor_id, inverse_of: :actor, dependent: :restrict_with_error

  enum :role, { member: "member", admin: "admin" }

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  def suspended?
    suspended_at.present?
  end

  # Ends every session and hides the posts, see Post.publicly_visible. The posts themselves are not touched.
  def suspend(by:, reason:)
    moderate("suspend_user", by: by, reason: reason, refusal: -> { suspension_refusal(by) }) do
      sessions.destroy_all
      update_columns(suspended_at: Time.current, updated_at: Time.current)
    end
  end

  def unsuspend(by:, reason: nil)
    moderate("unsuspend_user", by: by, reason: reason, refusal: -> { "This user is not suspended." unless suspended? }) do
      update_columns(suspended_at: nil, updated_at: Time.current)
    end
  end

  # Why +by+ cannot suspend this user now, or nil.
  def suspension_refusal(by)
    if self == by
      "You cannot suspend yourself."
    elsif admin?
      "An admin cannot be suspended."
    elsif suspended?
      "This user is already suspended."
    end
  end

  # The identity of the last sign-in with +provider+, or nil.
  def latest_identity(provider)
    identities.select { |identity| identity.provider == provider }.max_by { |identity| [ identity.updated_at, identity.id ] }
  end

  def display_name
    name.presence || username.presence || "Unnamed author"
  end

  # Younger accounts are limited in how many posts they publish a day.
  def new_account?
    created_at > 7.days.ago
  end

  def accepted_license?
    accepted_license_at.present?
  end

  def accept_license!(license)
    update!(accepted_license_at: Time.current, accepted_license: license) unless accepted_license?
  end

  # The user an OmniAuth sign-in belongs to: the one holding that identity, else
  # the one with the same verified email, else a new one. The stored role and a
  # returning user's email are never taken from the provider.
  def self.from_omniauth(auth)
    transaction do
      identity = Identity.find_by(provider: auth.provider, uid: auth.uid)
      user = identity&.user || first_sign_in(auth)
      # username, name and avatar are this identity's from here on. Its updated_at
      # says so, see User#latest_identity. Stamped only when another one is newer:
      # the export's ETag reads it, and would otherwise show every sign-in.
      identity.touch if identity && user.latest_identity(identity.provider) != identity
      user.assign_attributes(username: auth.info.nickname, name: auth.info.name, avatar_url: auth.info.image)
      # For the same reason a new avatar alone, which the export leaves out, moves no updated_at.
      user.save!(touch: user.username_changed? || user.name_changed?)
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
