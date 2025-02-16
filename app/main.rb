require 'json'
require 'stringio'
require 'securerandom'
require 'net/http'
require_relative './decoder'
require_relative './torrent_file_info'
require_relative './peer_connection'
require_relative './downloader'
require_relative './magnet_url_info'

DEFAULT_PIECE_BLOCK_SIZE = 16 * 1024

def main
  if ARGV.length < 2
    puts 'Usage: your_bittorrent.sh <command> <args>'
    exit(1)
  end

  command = ARGV[0]

  case command
  when 'decode'
    decode
  when 'info'
    print_info
  when 'peers'
    print_peers
  when 'handshake'
    print_handshake
  when 'download_piece'
    download_piece
  when 'download'
    download_full
  when 'magnet_parse'
    print_magnet_meta_info
  when 'magnet_handshake'
    print_magnet_handshake
  when 'magnet_info'
    print_magnet_info
  when 'magnet_download_piece'
    magnet_download_piece
  when 'magnet_download'
    magnet_download_full
  else
    raise NotImplementedError
  end
end

def decode
  decoded_str = Decoder.execute(StringIO.new(ARGV[1]))
  puts JSON.generate(decoded_str)
end

def print_info
  torrent_info = TorrentFileInfo.parse(ARGV[1])
  puts "Tracker URL: #{torrent_info.tracker_url}"
  puts "Length: #{torrent_info.info_length}"
  puts "Info Hash: #{torrent_info.info_hash}"
  puts "Piece Length: #{torrent_info.pieces_length}"
  puts "Piece Hashes: #{torrent_info.piece_hashes.join("\n")}"
end

def print_peers
  torrent_info = TorrentFileInfo.parse(ARGV[1])
  puts query_peers(torrent_info)
    .map { |peer| "#{peer[:ip_address]}:#{peer[:port]}" }
    .join("\n")
end

def print_handshake
  _, path, peer_address = ARGV
  peer_ip, peer_port = peer_address.split(':')
  torrent_info = TorrentFileInfo.parse(path)

  PeerConnection.open(peer_ip, peer_port.to_i, torrent_info) do |conn|
    puts "Peer ID: #{conn.peer_id}"
  end
end

def download_piece
  output_path, torrent_path = ARGV[2..4]
  piece_index = ARGV[4]&.to_i

  torrent_info = TorrentFileInfo.parse(torrent_path)
  peers = query_peers(torrent_info)
  peer_ip, peer_port = peers.first.values_at(:ip_address, :port)

  PeerConnection.open(peer_ip, peer_port, torrent_info) do |conn|
    output_content = Downloader.download_piece(conn, piece_index, torrent_info)
    File.open(output_path, 'w') do |file|
      file.write(output_content)
    end
  end
end

def download_full
  output_path, torrent_path = ARGV[2..4]
  torrent_info = TorrentFileInfo.parse(torrent_path)
  peer_addresses = query_peers(torrent_info)
  downloader = Downloader.new
  downloader.download_full(output_path, peer_addresses, torrent_info)
end

def magnet_download_full
  output_path, magnet_link = ARGV[2..4]
  magnet_url_info = MagnetUrlInfo.parse_from_link(magnet_link)
  peer_addresses = query_peers(magnet_url_info)
  peer_ip, peer_port = peer_addresses.first.values_at(:ip_address, :port)
  torrent_info = fetch_magnet_torrent_info(peer_ip, peer_port, magnet_url_info)

  downloader = Downloader.new
  downloader.download_full(output_path, peer_addresses, torrent_info)
end

def print_magnet_meta_info
  magnet_link = ARGV[1]
  raise 'Magnet link is required' unless magnet_link

  magnet_url_info = MagnetUrlInfo.parse_from_link(magnet_link)

  puts "Tracker URL: #{magnet_url_info.tracker_url}"
  puts "Info Hash: #{magnet_url_info.info_hash}"
end

def print_magnet_handshake
  magnet_link = ARGV[1]
  raise 'Magnet link is required' unless magnet_link

  magnet_url_info = MagnetUrlInfo.parse_from_link(magnet_link)
  peer = query_peers(magnet_url_info).first

  PeerConnection.open(peer[:ip_address], peer[:port], magnet_url_info) do |conn|
    raise 'Expected Bitfield response' unless conn.read_message[:type] == MessageTypes::BITFIELD

    puts "Peer ID: #{conn.peer_id}"

    if conn.supports_extensions?
      extension_msg = Encoder.execute({
                                        "m": {
                                          "ut_metadata": 16
                                        }
                                      })

      conn.send_extension_message(ExtendedMessageIDs::HANDSHAKE, extension_msg)
      res = conn.read_message
      raise 'Expected Extension Response' unless res[:type] == MessageTypes::EXTENDED

      peer_dict = Decoder.execute(StringIO.new(res[:payload]))
      peer_meta_ext_id = peer_dict.dig(:m, :ut_metadata)

      puts "Peer Metadata Extension ID: #{peer_meta_ext_id}"
    end
  end
end

def print_magnet_info
  magnet_link = ARGV[1]
  raise 'Magnet link is required' unless magnet_link

  magnet_url_info = MagnetUrlInfo.parse_from_link(magnet_link)
  peers = query_peers(magnet_url_info)
  peer_ip, peer_port = peers.first.values_at(:ip_address, :port)
  torrent_info = fetch_magnet_torrent_info(peer_ip, peer_port, magnet_url_info)

  puts "Tracker URL: #{torrent_info.tracker_url}"
  puts "Length: #{torrent_info.info_length}"
  puts "Info Hash: #{torrent_info.info_hash}"
  puts "Piece Length: #{torrent_info.pieces_length}"
  puts "Piece Hashes: #{torrent_info.piece_hashes.join("\n")}"
end

def download_piece
  output_path, torrent_path = ARGV[2..4]
  piece_index = ARGV[4]&.to_i

  torrent_info = TorrentFileInfo.parse(torrent_path)
  peers = query_peers(torrent_info)
  peer_ip, peer_port = peers.first.values_at(:ip_address, :port)

  PeerConnection.open(peer_ip, peer_port, torrent_info) do |conn|
    output_content = Downloader.download_piece(conn, piece_index, torrent_info)
    File.open(output_path, 'w') do |file|
      file.write(output_content)
    end
  end
end

def magnet_download_piece
  output_path, magnet_link = ARGV[2..4]
  piece_index = ARGV[4]&.to_i

  magnet_url_info = MagnetUrlInfo.parse_from_link(magnet_link)
  peers = query_peers(magnet_url_info)
  peer_ip, peer_port = peers.first.values_at(:ip_address, :port)
  torrent_info = fetch_magnet_torrent_info(peer_ip, peer_port, magnet_url_info)

  PeerConnection.open(peer_ip, peer_port, torrent_info) do |conn|
    output_content = Downloader.download_piece(conn, piece_index, torrent_info)
    File.open(output_path, 'w') do |file|
      file.write(output_content)
    end
  end
end

def fetch_magnet_torrent_info(ip_address, port, magnet_url_info)
  PeerConnection.open(ip_address, port, magnet_url_info) do |conn|
    raise 'Expected Bitfield response' unless conn.read_message[:type] == MessageTypes::BITFIELD

    if conn.supports_extensions?
      extension_msg = Encoder.execute({
                                        "m": {
                                          "ut_metadata": 16
                                        }
                                      })

      conn.send_extension_message(ExtendedMessageIDs::HANDSHAKE, extension_msg)
      handshake_resp = conn.read_message
      raise 'Expected Extension Response' unless handshake_resp[:type] == MessageTypes::EXTENDED

      peer_dict = Decoder.execute(StringIO.new(handshake_resp[:payload]))
      peer_meta_ext_id = peer_dict.dig(:m, :ut_metadata)

      conn.send_extension_message(peer_meta_ext_id, Encoder.execute({ 'msg_type': 0, 'piece': 0 }))
      res = conn.read_message
      raise 'Expected Extension Response' unless handshake_resp[:type] == MessageTypes::EXTENDED

      res_stream = StringIO.new(res[:payload])
      _meta_piece_info = Decoder.execute(res_stream)

      metadata = { info: Decoder.execute(res_stream, res_stream.pos) }
      metadata.merge!(announce: magnet_url_info.tracker_url)
      return TorrentFileInfo.from_metadata(metadata)
    end
  end
end

def query_peers(metadata)
  params = {
    info_hash: metadata.info_digest,
    peer_id: SecureRandom.bytes(20),
    port: 6881,
    uploaded: 0,
    downloaded: 0,
    left: metadata.is_a?(TorrentFileInfo) ? metadata.info_length : 999,
    compact: 1
  }

  uri = URI(metadata.tracker_url)
  uri.query = URI.encode_www_form(params)

  res_stream = StringIO.new
  Net::HTTP.get_response(uri) { |res| res.read_body(res_stream) }

  res_info = Decoder.execute(res_stream)
  peers_data = res_info[:peers]
  peers = []

  offset = 0
  while offset < peers_data.length
    ip_address = peers_data.slice(offset, 4).unpack('C*').join('.')
    port = peers_data.slice(offset + 4, 2).unpack1('n')
    offset += 6
    peers << { ip_address: ip_address, port: port }
  end

  peers
end

main
