package com.godot.game.harmony;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.Closeable;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/** A single ordered, full duplex RFCOMM stream. Neither blocking direction runs on the game thread. */
final class FlightChannel implements Closeable {
    static final int MAX_FRAME = 256 * 1024;
    static final int MAX_PENDING = 512;
    private static final int BYTE_LIMIT = 4 * MAX_FRAME;
    private final AtomicInteger queuedIn = new AtomicInteger();
    private final AtomicInteger queuedOut = new AtomicInteger();
    private final ArrayBlockingQueue<byte[]> input = new ArrayBlockingQueue<>(MAX_PENDING);
    private final ArrayBlockingQueue<byte[]> output = new ArrayBlockingQueue<>(MAX_PENDING);
    private final AtomicBoolean closed = new AtomicBoolean();
    private final Closeable socket;
    private final Thread writer;
    private volatile IOException failure;

    FlightChannel(Closeable socket, OutputStream stream) {
        this.socket = socket;
        writer = new Thread(() -> writePackets(stream), "FlightRadio-TX");
    }

    /** The thread that opened the socket becomes the reader. */
    void receive(InputStream stream) throws IOException {
        if (closed.get()) return;
        writer.start();
        DataInputStream reader = new DataInputStream(new BufferedInputStream(stream));
        try {
            while (!closed.get()) {
                int size = reader.readInt();
                if (size <= 0 || size > MAX_FRAME) throw new IOException("Invalid Bluetooth frame size");
                if (queuedIn.addAndGet(size) > BYTE_LIMIT) throw new IOException("Bluetooth input stalled");
                byte[] packet = new byte[size];
                reader.readFully(packet);
                if (!input.offer(packet)) throw new IOException("Bluetooth receive queue full");
            }
        } catch (IOException error) {
            if (failure != null) throw failure;
            if (!closed.get()) throw error;
        } finally {
            close();
        }
    }

    private void writePackets(OutputStream stream) {
        DataOutputStream sink = new DataOutputStream(new BufferedOutputStream(stream));
        try {
            while (!closed.get()) {
                byte[] packet = output.take();
                queuedOut.addAndGet(-packet.length);
                sink.writeInt(packet.length);
                sink.write(packet);
                if (output.isEmpty()) sink.flush();
            }
        } catch (InterruptedException cancelled) {
            Thread.currentThread().interrupt();
        } catch (IOException error) {
            failure = error;
        } finally {
            try {
                close();
            } catch (IOException error) {
                if (failure != null) failure.addSuppressed(error);
                else failure = error;
            }
        }
    }

    // Same byte counts as the backpressure checks. Reading them must never drain a frame.
    int pendingBytes(boolean outgoing) {
        return (outgoing ? queuedOut : queuedIn).get();
    }

    byte[] poll() {
        byte[] result = input.poll();
        if (result != null) queuedIn.addAndGet(-result.length);
        return result;
    }

    boolean send(byte[] packet) {
        if (closed.get() || packet.length == 0 || packet.length > MAX_FRAME) return false;
        if (queuedOut.addAndGet(packet.length) <= BYTE_LIMIT && output.offer(packet)) return true;
        queuedOut.addAndGet(-packet.length);
        return false;
    }

    @Override public void close() throws IOException {
        if (closed.compareAndSet(false, true)) {
            writer.interrupt();
            socket.close();
        }
    }
}
