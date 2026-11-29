/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   simple.c                                           :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: tisilva <tisilva@student.42lisboa.com>     +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/27 08:17:46 by tisilva           #+#    #+#             */
/*   Updated: 2026/11/27 08:35:54 by tisilva          ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

static unsigned int find_min(t_stack *a)
{
	int min;
	unsigned int pos_min;
	unsigned int position;

	min = a->value;
	pos_min = 0;
	position = 0;
	while (a)
	{
		if (min > a->value)
		{
			min = a->value;
			pos_min = position;
		}
		a = a->next;
		position++;
	}
	return (pos_min);
}

void simple_algorithm(t_data *data)
{
	unsigned int pos_min;

	while (!is_sorted(data->a))
	{
		pos_min = find_min(data->a);
		if (pos_min <= stacksize(data->a) / 2)
			while (pos_min-- > 0)
				rotate(data, &data->a, 'a');
		else
			while (pos_min++ < stacksize(data->a))
				reverse_rotate(data, &data->a, 'a');
		if (!is_sorted(data->a))
			push(data, &data->a, &data->b, 'b');
	}
	while (stacksize(data->b) > 0)
		push(data, &data->b, &data->a, 'a');
}
