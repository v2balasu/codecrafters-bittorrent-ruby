require 'forwardable'

class PeerConnection
  attr_reader :peer_id

  extend Forwardable

  def_delegators :@socket, :puts, :write, :read

  def initialize(socket, peer_id)
    @socket = socket
    @peer_id = peer_id
  end

  class << self
    def open(ip_address, port, torrent_info)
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
      yield conn
      socket.close
    end

    private :new
  end
end
