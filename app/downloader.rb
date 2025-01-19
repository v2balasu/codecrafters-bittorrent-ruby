class Downloader
  def download_piece(peer_connection, torrent_info, output_path, piece_index)
    raise 'Expected BITFIELD message' unless peer_connection.read_message[:type] == MessageTypes::BITFIELD

    peer_connection.send_message(MessageTypes::INTERESTED)

    raise 'Expected UNCHOKE message' unless peer_connection.read_message[:type] == MessageTypes::UNCHOKE

    expected_hash = torrent_info.piece_hashes[piece_index]
    remaining_file_length = torrent_info.info_length - piece_index * torrent_info.pieces_length
    remaining_piece_length = torrent_info.pieces_length
    output_file = File.open(output_path, 'w')

    loop do
      block_size = [DEFAULT_PIECE_BLOCK_SIZE, remaining_file_length, remaining_piece_length].min
      break unless block_size.positive?

      payload = [piece_index, output_file.size, block_size].flatten.pack('N*')
      peer_connection.send_message(MessageTypes::REQUEST, payload)

      piece_res = peer_connection.read_message
      block_content = piece_res[:payload][8..]
      output_file.write(block_content)

      remaining_file_length -= block_content.bytes.length
      remaining_piece_length -= block_content.bytes.length
    end

    file_hash = Digest::SHA1.file(output_file)
    output_file.close

    return unless file_hash != expected_hash

    File.delete(output_path)
    raise 'Invalid Piece Hash'
  end
end
