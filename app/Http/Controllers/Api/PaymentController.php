<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

class PaymentController extends Controller
{
    public function createTransaction(Request $request)
    {
        $request->validate([
            'total_harga' => 'required|integer|min:1000',
            'customer_name' => 'required|string',
            'customer_email' => 'required|email',
        ]);

        \Midtrans\Config::$serverKey = config('services.midtrans.serverKey');
        \Midtrans\Config::$isProduction = config('services.midtrans.isProduction');
        \Midtrans\Config::$isSanitized = config('services.midtrans.isSanitized');
        \Midtrans\Config::$is3ds = config('services.midtrans.is3ds');

        $orderId = 'ORD-' . Str::uuid()->toString();

        $payload = [
            'transaction_details' => [
                'order_id' => $orderId,
                'gross_amount' => $request->total_harga,
            ],
            'customer_details' => [
                'first_name' => $request->customer_name,
                'email' => $request->customer_email,
            ],
        ];

        $snapToken = \Midtrans\Snap::getSnapToken($payload);

        return response()->json([
            'order_id' => $orderId,
            'snap_token' => $snapToken
        ]);
    }
}
