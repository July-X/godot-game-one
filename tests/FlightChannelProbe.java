package com.godot.game.harmony;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.PipedInputStream;
import java.io.PipedOutputStream;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicReference;

/** Run with javac/java, without Android or a radio. Pipes deliberately split and merge frames. */
public final class FlightChannelProbe {
    private static int passed;

    private static void check(boolean condition, String label) {
        if (!condition) throw new AssertionError(label);
        passed++;
    }

    private static byte[] take(FlightChannel pipe) throws InterruptedException {
        long until = System.nanoTime() + 3_000_000_000L;
        while (System.nanoTime() < until) {
            byte[] packet = pipe.poll();
            if (packet != null) return packet;
            Thread.sleep(1);
        }
        throw new AssertionError("Frame timeout");
    }

    private static void malformed(int length, int sent) throws IOException {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream data = new DataOutputStream(bytes);
        data.writeInt(length);
        data.write(new byte[sent]);
        FlightChannel receiver = new FlightChannel(() -> {}, bytes);
        try {
            receiver.receive(new ByteArrayInputStream(bytes.toByteArray()));
            throw new AssertionError("Invalid frame accepted");
        } catch (IOException expected) {
            check(receiver.poll() == null, "Partial frame exposed");
        }
    }

    public static void main(String[] args) throws Exception {
        PipedInputStream input = new PipedInputStream(257);
        PipedOutputStream output = new PipedOutputStream(input);
        AtomicReference<Throwable> failure = new AtomicReference<>();
        FlightChannel link = new FlightChannel(() -> {
            output.close();
            input.close();
        }, output);
        Thread reader = new Thread(() -> {
            try { link.receive(input); }
            catch (IOException error) { failure.set(error); }
        });
        reader.start();
        try {
            check(link.pendingBytes(false) == 0 && link.pendingBytes(true) == 0, "Queue starts empty");
            check(link.send(new byte[]{7, 8}), "Sample TX refused");
            long deadline = System.nanoTime() + 3_000_000_000L;
            while (link.pendingBytes(false) == 0 && System.nanoTime() < deadline) Thread.sleep(1);
            check(link.pendingBytes(false) == 2 && link.pendingBytes(true) == 0, "Unread bytes");
            check(Arrays.equals(take(link), new byte[]{7, 8}) && link.pendingBytes(false) == 0,
                    "Sampling must not consume or duplicate packets");
            for (int length : new int[]{1, 255, 256, 257, 4096, 65536, FlightChannel.MAX_FRAME}) {
                byte[] data = new byte[length];
                for (int i = 0; i < length; i++) data[i] = (byte) (i % 251);
                check(link.send(data), "TX refused");
                check(Arrays.equals(take(link), data), "Payload changed");
            }
            for (int i = 0; i < 80; i++) check(link.send(new byte[]{(byte) i}), "Burst refused");
            for (int i = 0; i < 80; i++) check(take(link)[0] == i, "Ordering");
            check(!link.send(new byte[FlightChannel.MAX_FRAME + 1]), "Oversized TX");
            check(!link.send(new byte[0]), "Empty TX");
        } finally {
            link.close();
        }
        reader.join(2000);
        check(!reader.isAlive() && failure.get() == null, "Reader did not cancel");
        check(!link.send(new byte[]{1}), "Queued after close");
        malformed(0, 0);
        malformed(-1, 0);
        malformed(FlightChannel.MAX_FRAME + 1, 1);
        malformed(512, 7);
        System.out.println("FlightChannel pass=" + passed);
    }
}
