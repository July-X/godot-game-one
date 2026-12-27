package com.godot.game.harmony;

import android.annotation.SuppressLint;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Build;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.LinkedHashMap;
import java.util.Map;

/** One bounded, foreground discovery. Don't keep a receiver or device history across searches. */
@SuppressLint("MissingPermission")
final class NearbyDevices {
    private static final String TAG = "FlightNearby";
    private static final int MAX_DEVICES = 64;
    private final Map<String, JSONObject> found = new LinkedHashMap<>();
    private Context context;
    private BluetoothAdapter adapter;
    private BroadcastReceiver receiver;
    private String status = "idle";
    private int revision;

    synchronized String start(Context owner, BluetoothAdapter radio) {
        stop();
        found.clear();
        revision++;
        context = owner;
        adapter = radio;
        IntentFilter filter = new IntentFilter(BluetoothDevice.ACTION_FOUND);
        filter.addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED);
        filter.addAction(BluetoothAdapter.ACTION_DISCOVERY_STARTED);
        BroadcastReceiver next = new BroadcastReceiver() {
            private boolean started;

            @Override public void onReceive(Context owner, Intent event) {
                synchronized (NearbyDevices.this) {
                    if (receiver != this) return; // Stale callback from a cancelled scan.
                    String action = event.getAction();
                    try {
                        if (BluetoothAdapter.ACTION_DISCOVERY_STARTED.equals(action)) {
                            started = true;
                        } else if (BluetoothDevice.ACTION_FOUND.equals(action)) {
                            BluetoothDevice device = readDevice(event);
                            if (device != null) add(device, event.getStringExtra(BluetoothDevice.EXTRA_NAME));
                        } else if (BluetoothAdapter.ACTION_DISCOVERY_FINISHED.equals(action) && started
                                && !adapter.isDiscovering()) {
                            finish("complete", false);
                        }
                    } catch (SecurityException denied) {
                        finish("denied", true);
                    } catch (RuntimeException | JSONException badResult) {
                        Log.w(TAG, "Ignoring invalid scan result: " + badResult.getClass().getSimpleName());
                    }
                }
            }
        };
        try {
            // Bluetooth broadcasts come from a privileged system process with its own UID.
            if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(next, filter, Context.RECEIVER_EXPORTED);
            else context.registerReceiver(next, filter);
            receiver = next;
            if (radio.startDiscovery()) status = "searching";
            else finish("unavailable", false);
        } catch (SecurityException denied) {
            finish("denied", false);
        } catch (RuntimeException unavailable) {
            Log.w(TAG, "Discovery unavailable", unavailable);
            finish("unavailable", false);
        }
        return status;
    }

    @SuppressWarnings("deprecation") // The typed overload was introduced in API 33.
    private static BluetoothDevice readDevice(Intent event) {
        if (Build.VERSION.SDK_INT >= 33)
            return event.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice.class);
        return event.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE);
    }

    private void add(BluetoothDevice device, String label) throws JSONException {
        String address = device.getAddress();
        if (!BluetoothAdapter.checkBluetoothAddress(address)
                || device.getType() == BluetoothDevice.DEVICE_TYPE_LE) return;
        if (found.size() >= MAX_DEVICES && !found.containsKey(address)) return;
        if (label == null || label.trim().isEmpty()) label = device.getName();
        if (label == null || label.trim().isEmpty()) {
            if (found.containsKey(address)) return;
            label = "蓝牙设备 · " + address.substring(12).replace(":", "");
        }
        found.put(address, new JSONObject().put("id", address).put("name", label));
        revision++;
    }

    synchronized String update(int lastSeen) {
        if (revision == lastSeen) return "";
        try {
            return new JSONObject().put("revision", revision).put("status", status)
                    .put("devices", new JSONArray(found.values())).toString();
        } catch (JSONException invalid) {
            Log.w(TAG, "Cannot report discovery", invalid);
            return "";
        }
    }

    synchronized void stop() {
        finish("idle", true);
        found.clear();
    }

    private void finish(String result, boolean cancel) {
        status = result;
        revision++;
        if (receiver != null) {
            try {
                context.unregisterReceiver(receiver);
            } catch (RuntimeException removed) {
                Log.w(TAG, "Cannot release scan receiver", removed);
            }
            receiver = null;
            if (cancel) {
                try {
                    adapter.cancelDiscovery();
                } catch (RuntimeException unavailable) {
                    Log.w(TAG, "Cannot cancel scan", unavailable);
                }
            }
        }
        adapter = null;
        context = null;
    }
}
