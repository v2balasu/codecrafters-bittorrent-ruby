class MessageTypes
  CHOKE = 0
  UNCHOKE = 1
  INTERESTED = 2
  NOT_INTERESTED = 3
  HAVE = 4
  BITFIELD = 5
  REQUEST = 6
  PIECE = 7
  CANCEL = 8
end

class PeerConnection
  attr_reader :peer_id

  def initialize(socket, peer_id)
    @socket = socket
    @peer_id = peer_id
  end

  def read_message
    length = @socket.read(4).unpack1('N')
    type = @socket.read(1).ord
    payload = length == 1 ? nil : @socket.read(length - 1)

    { type: type, payload: payload }
  end

  def send_message(type, payload = nil)
    length = 1 + (payload.nil? ? 0 : payload.bytes.length)
    msg = [length, type, payload&.bytes]
          .flatten
          .compact
          .pack('NC*')

    @socket.write(msg)
  end

  def close
    @socket.close
  end

  class << self
    def open(ip_address, port, torrent_info, &block)
      handshake = [
        19,
        'BitTorrent protocol'.bytes,
        Array.new(8, 0),
        torrent_info.info_digest.bytes,
        SecureRandom.bytes(20).bytes
      ].flatten.pack('C*')

      socket = TCPSocket.new(ip_address, port)
      socket.write(handshake)
      res = socket.read(68)
      peer_id = res[48..].unpack1('H*')
      conn = new(socket, peer_id)

      return conn unless block

      yield conn
      conn.close
    end

    private :new
  end
end
