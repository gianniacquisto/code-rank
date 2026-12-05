# The bytes of uploads, good and hostile, built here so the tests show what each one holds.
module UploadFiles
  PNG = "\x89PNG\r\n\x1A\n".b + ("\0".b * 24)
  WEBP = "RIFF".b + [ 24 ].pack("V") + "WEBPVP8 ".b + ("\0".b * 16)
  SVG = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><rect width="10" height="10" fill="red"/></svg>)

  def svg(inner = "", attributes = "")
    %(<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" #{attributes}>#{inner}</svg>)
  end

  # What the upload form sends: the bytes under a file name and a type of the sender's choosing.
  def uploaded_file(bytes, name = "diagram.png", type = "image/png")
    file = Tempfile.new("upload")
    file.binmode
    file.write(bytes)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, type, true, original_filename: name)
  end
end
