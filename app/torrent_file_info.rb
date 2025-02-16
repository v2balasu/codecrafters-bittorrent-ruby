require 'digest'
require_relative './encoder'

class TorrentFileInfo
  attr_reader :metadata, :tracker_url, :info_length, :info_hash, :info_digest, :pieces_length, :piece_hashes

  def self.parse(file_path)
    metadata = File.open(file_path) { |file| Decoder.execute(file) }
    from_metadata(metadata)
  end

  def self.from_metadata(metadata)
    encoded_info = Encoder.execute(metadata[:info])
    info_hash = Digest::SHA1.hexdigest(encoded_info)
    info_digest = Digest::SHA1.digest(encoded_info)
    piece_length = metadata.dig(:info, :"piece length")
    pieces = metadata.dig(:info, :pieces)

    offset = 0
    piece_hashes = []
    while offset < pieces.length
      piece_hashes << pieces[offset...(offset + 20)].unpack('H*')
      offset += 20
    end

    TorrentFileInfo.new(
      metadata,
      metadata[:announce],
      metadata.dig(:info, :length),
      info_hash,
      info_digest,
      piece_length,
      piece_hashes.flatten
    )
  end

  private

  def initialize(metadata, tracker_url, info_length, info_hash, info_digest, pieces_length, piece_hashes)
    @metadata = metadata
    @tracker_url = tracker_url
    @info_length = info_length
    @info_hash = info_hash
    @info_digest = info_digest
    @pieces_length = pieces_length
    @piece_hashes = piece_hashes
  end
end
