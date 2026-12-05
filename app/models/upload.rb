# An image a user uploaded for their posts: a plain file under storage/uploads, and
# this row saying whose it is. The bytes are hostile input: the type comes from them,
# never from the name or the type the browser sent.
class Upload < ApplicationRecord
  MAX_BYTES = 2.megabytes
  # Per user, so one account cannot fill the volume.
  QUOTA_BYTES = 50.megabytes
  EXTENSIONS = { "image/png" => "png", "image/webp" => "webp", "image/svg+xml" => "svg" }.freeze
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b

  belongs_to :user

  validates :path, :byte_size, presence: true
  validates :content_type, inclusion: { in: EXTENSIONS.keys }

  def self.root
    Rails.configuration.x.uploads_root
  end

  # Answers the upload: stored when persisted?, else with the reason in errors.
  def self.store(user:, file:)
    upload = new(user: user)
    return upload.refuse("Choose a file to upload.") unless file.respond_to?(:read)
    return upload.refuse("The file is larger than #{MAX_BYTES / 1.megabyte} MB.") if file.size > MAX_BYTES

    bytes = file.read.to_s.b
    return upload.refuse("The file is empty.") if bytes.empty?

    upload.keep(bytes)
  end

  def url
    "/uploads/#{path}"
  end

  def file
    self.class.root.join(path)
  end

  # Public, unless the owner is suspended: then admins only, like their posts.
  def visible_to?(someone)
    !user.suspended? || !!someone&.admin?
  end

  def refuse(reason)
    errors.add(:base, reason)
    self
  end

  # Names, records and writes the bytes, or refuses them.
  def keep(bytes)
    type, refusal = identify(bytes)
    return refuse(refusal) if refusal

    # On SQLite the transaction holds the write lock from its start, so two uploads
    # cannot both fit into the last of the quota.
    transaction do
      if self.class.where(user_id: user_id).sum(:byte_size) + bytes.bytesize > QUOTA_BYTES
        next refuse("This file would take you past your #{QUOTA_BYTES / 1.megabyte} MB of uploads.")
      end

      update!(content_type: type, byte_size: bytes.bytesize, path: "#{Time.current.year}/#{SecureRandom.hex(16)}.#{EXTENSIONS.fetch(type)}")
      write(bytes)
    end
    self
  end

  private
    # [ content type, nil ] or [ nil, why not ].
    def identify(bytes)
      return "image/png" if bytes.start_with?(PNG_SIGNATURE)
      return "image/webp" if bytes.byteslice(0, 4) == "RIFF" && bytes.byteslice(8, 4) == "WEBP"

      case SvgCheck.call(bytes)
      when :safe then "image/svg+xml"
      when :unsafe then [ nil, "SVG refused: it has to be plain UTF-8 without scripts, event handlers, foreignObject, HTML, a DTD subset or links outside the file." ]
      else [ nil, "Only PNG, WebP and SVG images can be uploaded." ]
      end
    end

    # A write that fails rolls the row back and leaves no part of a file.
    def write(bytes)
      FileUtils.mkdir_p(file.dirname)
      File.open(file, File::WRONLY | File::CREAT | File::EXCL) do |stream|
        stream.binmode
        stream.write(bytes)
      end
    rescue SystemCallError
      FileUtils.rm_f(file)
      raise
    end
end
